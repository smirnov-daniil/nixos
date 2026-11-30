import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import httpx
from mcp import Client, StdioServerParameters
from pydantic import ValidationError

import server


QUESTIONS = [
    {"type": "predicate", "name": "actionable", "instructions": "Does this need action?"},
    {"type": "choice", "name": "route", "instructions": "Select a route.",
     "choices": [{"value": "quick"}, {"value": "deep", "description": "Complex tasks"}]},
    {"type": "score", "name": "severity", "instructions": "Rate severity.",
     "levels": [{"label": "minor"}, {"label": "major"}]},
]
ANSWERS = [
    {"type": "predicate", "name": "actionable", "probability": 0.9},
    {"type": "choice", "name": "route", "choice": "quick", "confidence": 0.7,
     "probabilities": [{"value": "quick", "probability": 0.8},
                       {"value": "deep", "probability": 0.2}]},
    {"type": "score", "name": "severity", "score": 0.25, "confidence": 0.6,
     "probabilities": [{"value": 0, "probability": 0.75},
                       {"value": 1, "probability": 0.25}]},
]


class CredentialTests(unittest.TestCase):
    def test_environment_takes_precedence_and_file_can_rotate(self):
        with tempfile.TemporaryDirectory() as directory:
            key_file = Path(directory) / "key"
            key_file.write_text("test-file-key\n")
            with patch.dict(os.environ, {"OPENAI_API_KEY": "test-env-key",
                                         "LUNA_DECISIONS_API_KEY_FILE": str(key_file)}, clear=True):
                self.assertEqual(server.api_key(), "test-env-key")
                del os.environ["OPENAI_API_KEY"]
                self.assertEqual(server.api_key(), "test-file-key")
                key_file.write_text("test-rotated-key\n")
                self.assertEqual(server.api_key(), "test-rotated-key")

    def test_missing_empty_and_multiline_keys_fail_without_exposing_content(self):
        with tempfile.TemporaryDirectory() as directory:
            key_file = Path(directory) / "key"
            with patch.dict(os.environ, {"LUNA_DECISIONS_API_KEY_FILE": str(key_file)}, clear=True):
                with self.assertRaisesRegex(server.ToolError, "Set OPENAI_API_KEY"):
                    server.api_key()
                for key in ("", "sensitive-value\nsecond-line"):
                    key_file.write_text(key)
                    with self.assertRaises(server.ToolError) as error:
                        server.api_key()
                    self.assertNotIn("sensitive-value", str(error.exception))

    def test_default_xdg_key_file(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "luna-decisions/api-key"
            path.parent.mkdir()
            path.write_text("test-xdg-key")
            with patch.dict(os.environ, {"XDG_CONFIG_HOME": directory}, clear=True):
                self.assertEqual(server.api_key(), "test-xdg-key")


class DecisionTests(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.env = patch.dict(os.environ, {"OPENAI_API_KEY": "test-key",
                                          "OPENAI_PROJECT_ID": "test-project"}, clear=True)
        self.env.start()
        self.addCleanup(self.env.stop)

    async def test_all_question_types_through_mcp_and_http(self):
        evidence = [{"role": "user", "content": [
            {"type": "input_text", "text": "Classify this task."},
            {"type": "input_image", "image_url": "https://example.com/image.png"},
            {"type": "input_json", "data": {"attempts": 2}},
        ]}]
        calls = []
        expected = {"answers": ANSWERS, "usage": {"input_tokens": 123}}

        def handle(request):
            calls.append(request)
            self.assertEqual(str(request.url), server.ENDPOINT)
            self.assertEqual(request.headers["Authorization"], "Bearer test-key")
            self.assertEqual(request.headers["OpenAI-Project"], "test-project")
            self.assertEqual(json.loads(request.content), {
                "model": "gpt-6-luna", "input": evidence,
                "questions": QUESTIONS, "prompt_cache_key": "workflow",
            })
            return httpx.Response(200, json=expected)

        http = httpx.AsyncClient(transport=httpx.MockTransport(handle))
        with patch("server.httpx.AsyncClient", return_value=http):
            async with Client(server.mcp) as client:
                result = await client.call_tool("luna_decide", {
                    "input": evidence, "questions": QUESTIONS, "prompt_cache_key": "workflow",
                })
                self.assertFalse(result.is_error)
                self.assertEqual(result.structured_content, expected)
        self.assertEqual(len(calls), 1)

    async def test_http_errors_hide_response_body_and_do_not_retry(self):
        for status in (302, 400, 401, 403, 429, 500):
            with self.subTest(status=status):
                calls = []

                def handle(request):
                    calls.append(request)
                    return httpx.Response(status, text="private-input test-key",
                                          headers={"Location": "https://example.com"})

                async with httpx.AsyncClient(transport=httpx.MockTransport(handle)) as client:
                    with self.assertRaisesRegex(server.ToolError, f"HTTP {status}") as error:
                        await server.request_decision(
                            server.DecisionRequest(input="private-input", questions=QUESTIONS), client)
                self.assertNotIn("private-input", str(error.exception))
                self.assertNotIn("test-key", str(error.exception))
                self.assertEqual(len(calls), 1)

    async def test_timeout_is_reported_without_replaying_request(self):
        calls = []

        def handle(request):
            calls.append(request)
            raise httpx.ReadTimeout("private detail", request=request)

        async with httpx.AsyncClient(transport=httpx.MockTransport(handle)) as client:
            with self.assertRaisesRegex(server.ToolError, "may have been processed"):
                await server.request_decision(
                    server.DecisionRequest(input="task", questions=QUESTIONS), client)
        self.assertEqual(len(calls), 1)

    async def test_refusal_is_preserved_and_malformed_response_fails(self):
        refusal = {"answers": [{"type": "refusal", "name": "actionable"}]}
        for payload in (refusal, {}, {"answers": []}, ["unexpected"]):
            async with httpx.AsyncClient(transport=httpx.MockTransport(
                    lambda request: httpx.Response(200, json=payload))) as client:
                request = server.DecisionRequest(input="task", questions=QUESTIONS[:1])
                if payload == refusal:
                    self.assertEqual(await server.request_decision(request, client), refusal)
                else:
                    with self.assertRaisesRegex(server.ToolError, "unexpected answers"):
                        await server.request_decision(request, client)

    async def test_invalid_questions_are_rejected_before_http(self):
        invalid_questions = [[], QUESTIONS[:1] * 2,
                             [{**QUESTIONS[1], "choices": [{"value": "one"}]}],
                             [{**QUESTIONS[1], "choices": [{"value": "same"}] * 2}],
                             [{**QUESTIONS[2], "levels": [{"label": "one"}]}]]
        with patch("server.request_decision") as request:
            async with Client(server.mcp) as client:
                for questions in invalid_questions:
                    result = await client.call_tool("luna_decide", {
                        "input": "task", "questions": questions,
                    })
                    self.assertTrue(result.is_error)
        request.assert_not_called()
        with self.assertRaises(ValidationError):
            server.DecisionRequest(input="task", questions=QUESTIONS, model="another-model")

    async def test_stdio_discovery_and_missing_credentials(self):
        with tempfile.TemporaryDirectory() as directory:
            params = StdioServerParameters(
                command=sys.executable,
                args=[str(Path(__file__).with_name("server.py"))],
                env={**os.environ, "OPENAI_API_KEY": "",
                     "LUNA_DECISIONS_API_KEY_FILE": str(Path(directory) / "missing-key")},
            )
            async with Client(params, mode="legacy", read_timeout_seconds=10) as client:
                tools = await client.list_tools()
                self.assertEqual([tool.name for tool in tools.tools], ["luna_decide"])
                result = await client.call_tool("luna_decide", {
                    "input": "task", "questions": QUESTIONS[:1],
                })
                self.assertTrue(result.is_error)
                self.assertIn("Set OPENAI_API_KEY", result.content[0].text)


if __name__ == "__main__":
    unittest.main()
