import fcntl
import json
import os
from pathlib import Path
import select
import signal
import stat
import subprocess
import sys
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parent
ANSWER = {"answer": "Проверьте pwd.", "commands": [], "needs_clarification": False}
MCP_SECRET = "secret-from-config-read"
SERVER_REQUESTS = {
    "item/commandExecution/requestApproval": {"decision": "decline"},
    "item/fileChange/requestApproval": {"decision": "decline"},
    "item/permissions/requestApproval": {"permissions": {}, "scope": "turn"},
    "item/tool/requestUserInput": {"answers": {}},
    "item/tool/call": {"contentItems": [], "success": False},
    "mcpServer/elicitation/request": {"action": "decline"},
}
LEGACY_APPROVAL_REQUESTS = ("execCommandApproval", "applyPatchApproval")
FAKE_CODEX = r'''
import base64
import hashlib
import json
import os
from pathlib import Path
import sys

args = sys.argv[1:]
root = Path(os.environ["TEST_ROOT"])
scenario = os.environ["TEST_SCENARIO"]
thread, turn = "thread-1", "turn-1"


def log(**entry):
    with (root / "codex.jsonl").open("a") as output:
        print(json.dumps(entry), file=output)


def send_frame(payload, opcode=1):
    size = len(payload)
    if size < 126:
        length = bytes([size])
    elif size < 65536:
        length = b"\x7e" + size.to_bytes(2, "big")
    else:
        length = b"\x7f" + size.to_bytes(8, "big")
    sys.stdout.buffer.write(bytes([0x80 | opcode]) + length + payload)
    sys.stdout.buffer.flush()


def send(message):
    send_frame(json.dumps(message).encode())


def receive():
    stream = sys.stdin.buffer
    while header := stream.read(2):
        flags, length = header
        assert flags & 0x80 and length & 0x80, "expected a final, masked WebSocket frame"
        length &= 0x7f
        if length in (126, 127):
            length = int.from_bytes(stream.read(2 if length == 126 else 8), "big")
        mask = stream.read(4)
        payload = bytes(byte ^ mask[index % 4] for index, byte in enumerate(stream.read(length)))
        opcode = flags & 0x0f
        if opcode == 8:
            send_frame(payload, opcode=8)
            return None
        if opcode == 9:
            send_frame(payload, opcode=10)
            continue
        assert opcode == 1, "expected a WebSocket text message"
        return json.loads(payload)
    return None


def handshake():
    stream = sys.stdin.buffer
    assert stream.readline().startswith(b"GET "), "expected an HTTP Upgrade request"
    headers = {}
    while (line := stream.readline()) != b"\r\n":
        name, value = line.split(b":", 1)
        headers[name.lower()] = value.strip()
    assert headers[b"upgrade"].lower() == b"websocket"
    accept = base64.b64encode(hashlib.sha1(
        headers[b"sec-websocket-key"] + b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
    ).digest())
    sys.stdout.buffer.write(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                            b"Connection: Upgrade\r\nSec-WebSocket-Accept: " + accept + b"\r\n\r\n")
    sys.stdout.buffer.flush()


def event(method, **params):
    send({"method": method, "params": params})


def item(phase, text, item_id, thread_id=thread, turn_id=turn):
    event("item/completed", threadId=thread_id, turnId=turn_id,
          item={"type": "agentMessage", "phase": phase, "text": text, "id": item_id})


def completed(status="completed", thread_id=thread, turn_id=turn):
    error = {"message": "model rejected the prompt"} if status == "failed" else None
    event("turn/completed", threadId=thread_id,
          turn={"id": turn_id, "status": status, "items": [], "error": error})


log(argv=args)
if args == ["app-server", "daemon", "start"]:
    sys.exit(0)
if args[:2] != ["app-server", "proxy"]:
    sys.exit("unexpected Codex invocation")

handshake()
while (request := receive()) is not None:
    log(message=request)
    method = request.get("method")
    if "id" not in request or method is None:
        continue
    response = {"id": request["id"], "result": {}}
    params = request.get("params", {})
    if method == "initialize":
        response["result"] = {"userAgent": "test Codex"}
    elif method == "model/list":
        if scenario == "disconnect":
            sys.exit(0)
        if scenario == "invalid-json":
            send_frame(b"not JSON")
            continue
        if scenario == "invalid-message":
            send([])
            continue
        if "cursor" not in params:
            models, cursor = ["first", "second"], "more"
        else:
            models, cursor = ["second", "third"], None
        response["result"] = {"data": [{"id": name} for name in models], "nextCursor": cursor}
    elif method == "config/read":
        secret = os.environ["TEST_MCP_SECRET"]
        response["result"] = {"config": {"mcp_servers": {
            "local_tools": {"env": {"TOKEN": secret}},
            "remote-tools": {"bearer_token_env_var": secret, "enabled": True},
        }}}
    elif method in {"thread/start", "thread/resume"}:
        if method == "thread/resume" and scenario == "missing-thread":
            send({"id": request["id"], "error": {"code": -32602, "message": "no such thread"}})
            continue
        response["result"] = {"thread": {"id": thread, "status": {"type": "idle"}},
                              "approvalPolicy": "never",
                              "sandbox": {"type": "readOnly", "networkAccess": False}}
        if scenario == "unsafe-network":
            response["result"]["sandbox"]["networkAccess"] = True
        if scenario == "unsafe-sandbox":
            response["result"]["sandbox"]["type"] = "dangerFullAccess"
        if scenario == "unsafe-approval":
            response["result"]["approvalPolicy"] = "onRequest"
        if scenario == "active-turn":
            response["result"]["thread"]["status"]["type"] = "active"
    elif method == "turn/start":
        response["result"] = {"turn": {"id": turn, "status": "inProgress", "items": []}}
        if scenario == "cancel":
            send(response)
            (root / "ready").write_bytes(b"!")
            continue
        if scenario == "server-requests":
            for index, name in enumerate(json.loads(os.environ["TEST_SERVER_REQUESTS"])):
                request_id = 100 + index if index % 2 == 0 else f"server-{index}"
                send({"id": request_id, "method": name, "params": {}})
        if scenario != "early-completion":
            send(response)
        if scenario in {"failed", "interrupted"}:
            completed(scenario)
            continue
        if scenario == "interleaved":
            completed("failed", thread_id="other-thread")
            completed("failed", turn_id="other-turn")
            event("turn/started", threadId=thread, turn={"id": "other-turn", "status": "inProgress", "items": []})
        item("final_answer", os.environ["TEST_ANSWER"], "answer")
        if scenario == "interleaved":
            item("final_answer", "invalid answer from another thread", "wrong-thread", thread_id="other-thread")
            item("final_answer", "invalid answer from another turn", "wrong-turn", turn_id="other-turn")
            item("commentary", "Checking the next step...", "commentary")
        completed()
        if scenario == "interleaved":
            completed("failed", turn_id="other-turn")
        if scenario != "early-completion":
            continue
    elif method not in {"turn/interrupt", "thread/unsubscribe"}:
        sys.exit(f"unexpected request: {method}")
    send(response)
'''


class CodexClientTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="sysq-codex-test-")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.log = self.root / "codex.jsonl"
        self.session = self.root / "state" / "session.json"
        self.lock = self.session.with_name("session.json.lock")
        codex = self.root / "codex"
        codex.write_text(f"#!{sys.executable}\n" + FAKE_CODEX)
        codex.chmod(0o700)
        self.env = {
            **{name: value for name, value in os.environ.items()
               if name == "PYTHONPATH" or name.startswith("NIX_PYTHON")},
            "PATH": str(self.root), "HOME": str(self.root), "CODEX_HOME": str(self.root / "codex-home"),
            "TEST_ROOT": str(self.root), "TEST_ANSWER": json.dumps(ANSWER), "TEST_MCP_SECRET": MCP_SECRET,
            "TEST_SERVER_REQUESTS": json.dumps([*SERVER_REQUESTS, *LEGACY_APPROVAL_REQUESTS, "future/request"]),
        }
        self.prompt = self.root / "prompt"
        self.prompt.write_text("Where am I?\n")
        self.system = self.root / "system"
        self.system.write_text("Use the shell guide.\n")
        self.schema = SOURCE / "response-schema.json"

    def launch_args(self, *args, scenario="normal"):
        return {
            "args": [sys.executable, "-B", str(SOURCE / "codex_client.py"), *args],
            "cwd": self.root, "env": dict(self.env, TEST_SCENARIO=scenario), "text": True,
            "stdout": subprocess.PIPE, "stderr": subprocess.PIPE, "stdin": subprocess.DEVNULL,
            "umask": 0,
        }

    def run_client(self, *args, scenario="normal"):
        return subprocess.run(**self.launch_args(*args, scenario=scenario), timeout=10)

    def ask_args(self, model="openai-codex/gpt-test", web=False):
        args = ["ask", "--session-file", str(self.session), "--model", model,
                "--prompt-file", str(self.prompt), "--system-file", str(self.system),
                "--schema-file", str(self.schema)]
        return [*args, "--web"] if web else args

    def ask(self, *, model="openai-codex/gpt-test", web=False, scenario="normal"):
        return self.run_client(*self.ask_args(model, web), scenario=scenario)

    def reset(self):
        return self.run_client("reset", "--session-file", str(self.session))

    def entries(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()] if self.log.exists() else []

    def messages(self):
        return [entry["message"] for entry in self.entries() if "message" in entry]

    def requests(self, method):
        return [message["params"] for message in self.messages() if message.get("method") == method]

    def assert_answer(self, result):
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), ANSWER)

    def assert_error(self, result, detail):
        self.assertEqual(result.returncode, 1, (result.stderr, result.stdout))
        self.assertEqual(result.stdout, "")
        self.assertIn(detail, result.stderr)
        self.assertNotIn("Traceback", result.stderr)

    def test_handshake_and_paginated_models(self):
        result = self.run_client("models")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["first", "second", "third"])
        self.assertEqual(self.entries()[:2], [
            {"argv": ["app-server", "daemon", "start"]}, {"argv": ["app-server", "proxy"]},
        ])
        messages = self.messages()
        self.assertEqual([message["method"] for message in messages],
                         ["initialize", "initialized", "model/list", "model/list"])
        self.assertEqual(messages[0]["params"]["clientInfo"]["name"], "sysq")
        self.assertNotIn("id", messages[1])
        self.assertNotIn("cursor", messages[2]["params"])
        self.assertEqual(messages[3]["params"]["cursor"], "more")

    def test_separate_asks_use_explicit_socket_and_resume_saved_thread(self):
        socket = str(self.root / "shared.sock")
        self.env["SYSQ_CODEX_SOCKET"] = socket
        first = self.ask()
        self.assert_answer(first)
        self.assertEqual(json.loads(self.session.read_text()),
                         {"version": 1, "threadId": "thread-1", "web": False, "endpoint": socket})
        second = self.ask()
        self.assert_answer(second)
        self.assertEqual([entry["argv"] for entry in self.entries() if "argv" in entry],
                         [["app-server", "proxy", "--sock", socket]] * 2)
        start, = self.requests("thread/start")
        resume, = self.requests("thread/resume")
        self.assertEqual(resume, dict(start, threadId="thread-1", excludeTurns=True))
        self.assertEqual(self.requests("thread/unsubscribe"), [{"threadId": "thread-1"}] * 2)
        self.assertEqual(self.requests("config/read"), [{"cwd": str(self.root), "includeLayers": False}] * 2)
        self.assertEqual(start["developerInstructions"], self.system.read_text())
        self.assertEqual(start["model"], "gpt-test")
        self.assertEqual(start["approvalPolicy"], "never")
        self.assertEqual(start["sandbox"], "read-only")
        for server in ("local_tools", "remote-tools"):
            self.assertIs(start["config"][f"mcp_servers.{server}.enabled"], False)
        self.assertNotIn(MCP_SECRET, self.log.read_text() + self.session.read_text() + first.stderr + second.stderr)
        self.assertEqual(self.requests("turn/start"), [{
            "threadId": "thread-1", "model": "gpt-test", "cwd": str(self.root),
            "input": [{"type": "text", "text": self.prompt.read_text()}],
            "approvalPolicy": "never", "sandboxPolicy": {"type": "readOnly", "networkAccess": False},
            "outputSchema": json.loads(self.schema.read_text()),
        }] * 2)
        self.assertEqual(stat.S_IMODE(self.session.parent.stat().st_mode), 0o700)
        for path in (self.session, self.lock):
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)

    def test_expected_thread_is_checked_before_connecting(self):
        thread_file = self.root / "thread"
        self.assert_answer(self.run_client(*self.ask_args(), "--thread-id-file", str(thread_file)))
        self.assertEqual(thread_file.read_text(), "thread-1")
        self.assert_answer(self.run_client(*self.ask_args(), "--expected-thread-id", "thread-1"))
        self.log.unlink()
        self.assert_error(self.run_client(*self.ask_args(), "--expected-thread-id", "other-thread"),
                          "conversation changed")
        self.assertEqual(self.reset().returncode, 0)
        self.assert_error(self.run_client(*self.ask_args(), "--expected-thread-id", "thread-1"),
                          "conversation changed")
        self.assertEqual(self.entries(), [])

    def test_unsafe_policy_and_active_turn_are_rejected(self):
        for scenario in ("unsafe-network", "unsafe-sandbox", "unsafe-approval", "active-turn"):
            with self.subTest(scenario=scenario):
                detail = "active turn" if scenario == "active-turn" else "read-only sandbox"
                self.assert_error(self.ask(scenario=scenario), detail)
                self.assertEqual(self.requests("turn/start"), [])
                self.assertEqual(self.requests("turn/interrupt"), [])

    def test_only_one_exact_openai_codex_prefix_is_removed(self):
        models = [
            ("openai-codex/openai-codex/gpt", "openai-codex/gpt"),
            ("other/openai-codex/gpt", "other/openai-codex/gpt"),
            ("openai-codexish/gpt", "openai-codexish/gpt"),
        ]
        for model, expected in models:
            with self.subTest(model=model):
                self.assert_answer(self.ask(model=model))
                self.assertEqual(self.requests("turn/start")[-1]["model"], expected)
                self.assertEqual((self.requests("thread/start") + self.requests("thread/resume"))[-1]["model"], expected)

    def test_web_mode_is_persisted_and_neither_toggle_opens_a_proxy(self):
        for web in (False, True):
            with self.subTest(web=web):
                self.assertEqual(self.reset().returncode, 0)
                self.assert_answer(self.ask(web=web))
                self.assert_answer(self.ask(web=web))
                saved = self.session.read_bytes()
                self.assertIs(json.loads(saved)["web"], web)
                for method in ("thread/start", "thread/resume"):
                    self.assertEqual(self.requests(method)[-1]["config"]["web_search"], "live" if web else "disabled")
                entries = self.entries()
                self.assert_error(self.ask(web=not web), "web search mode changed")
                self.assertEqual(self.entries(), entries)
                self.assertEqual(self.session.read_bytes(), saved)

    def test_malformed_sessions_are_not_overwritten_or_sent_to_codex(self):
        self.session.parent.mkdir()
        for state in (b"{", b"[]", b'{"version":2,"threadId":"thread-1","web":false}',
                      b'{"version":1,"threadId":"","web":false}',
                      b'{"version":1,"threadId":"thread-1","web":"false"}'):
            with self.subTest(state=state):
                self.session.write_bytes(state)
                self.assert_error(self.ask(), "invalid session file")
                self.assertEqual(self.session.read_bytes(), state)
                self.assertEqual(self.entries(), [])

    def test_missing_thread_is_an_error_not_a_fresh_dialogue(self):
        self.assert_answer(self.ask())
        saved = self.session.read_bytes()
        self.log.unlink()
        self.assert_error(self.ask(scenario="missing-thread"), "no such thread")
        self.assertEqual(self.session.read_bytes(), saved)
        self.assertEqual(self.requests("thread/resume")[0]["threadId"], "thread-1")
        self.assertEqual(self.requests("thread/start"), [])
        self.assertEqual(self.requests("turn/start"), [])

    def test_server_requests_are_denied_or_answered_with_method_not_found(self):
        self.assert_answer(self.ask(scenario="server-requests"))
        replies = [message for message in self.messages() if "method" not in message]
        expected = [
            {"id": 100 + index if index % 2 == 0 else f"server-{index}", "result": denial}
            for index, denial in enumerate(SERVER_REQUESTS.values())
        ]
        self.assertEqual(len(replies), len(expected) + len(LEGACY_APPROVAL_REQUESTS) + 1)
        self.assertEqual(replies[:len(expected)], expected)
        for index, name in enumerate(LEGACY_APPROVAL_REQUESTS, len(expected)):
            with self.subTest(method=name):
                reply = replies[index]
                self.assertEqual(reply["id"], 100 + index if index % 2 == 0 else f"server-{index}")
                decision = reply["result"]["decision"]
                if decision != "abort":
                    self.assertIsInstance(decision, dict)
                    self.assertIsInstance(decision["denied"]["rejection"], str)
        self.assertEqual(replies[-1]["id"], 100 + len(expected) + len(LEGACY_APPROVAL_REQUESTS))
        self.assertEqual(replies[-1]["error"]["code"], -32601)
        self.assertNotIn("result", replies[-1])

    def test_unrelated_notifications_and_commentary_are_ignored(self):
        self.assert_answer(self.ask(scenario="interleaved"))

    def test_item_and_completion_before_start_response_are_retained(self):
        self.assert_answer(self.ask(scenario="early-completion"))

    def test_failed_or_interrupted_turn_does_not_emit_an_answer(self):
        for scenario, detail in (("failed", "model rejected the prompt"), ("interrupted", "interrupted")):
            with self.subTest(scenario=scenario):
                self.assert_error(self.ask(scenario=scenario), detail)

    def test_disconnect_and_invalid_protocol_messages_report_errors(self):
        for scenario, detail in (("disconnect", "disconnected"), ("invalid-json", "invalid JSON"),
                                 ("invalid-message", "invalid message")):
            with self.subTest(scenario=scenario):
                self.assert_error(self.run_client("models", scenario=scenario), detail)

    def test_reset_is_local_idempotent_and_respects_conversation_lock(self):
        self.assert_answer(self.ask())
        self.log.unlink()
        saved = self.session.read_bytes()
        with self.lock.open("r+") as held_lock:
            fcntl.flock(held_lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            for result in (self.reset(), self.ask()):
                self.assert_error(result, "another sysq request")
            self.assertEqual(self.session.read_bytes(), saved)
            self.assertEqual(self.entries(), [])
        for _ in range(2):
            result = self.reset()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertFalse(self.session.exists())
            self.assertEqual(self.entries(), [])

    def test_sigint_interrupts_turn_without_stopping_the_daemon(self):
        self.check_interrupt(signal.SIGINT)

    def test_sigterm_interrupts_turn_without_stopping_the_daemon(self):
        self.check_interrupt(signal.SIGTERM)

    def test_sighup_interrupts_turn_without_stopping_the_daemon(self):
        self.check_interrupt(signal.SIGHUP)

    def check_interrupt(self, signum):
        channel = self.root / "ready"
        os.mkfifo(channel)
        fd = os.open(channel, os.O_RDWR | os.O_NONBLOCK)
        self.addCleanup(os.close, fd)
        with subprocess.Popen(**self.launch_args(*self.ask_args(), scenario="cancel")) as process:
            try:
                self.assertTrue(select.select([fd], [], [], 5)[0], "Codex never received turn/start")
                self.assertEqual(os.read(fd, 1), b"!")
                process.send_signal(signum)
                stdout, stderr = process.communicate(timeout=10)
            finally:
                if process.poll() is None:
                    process.kill()
        self.assertEqual(process.returncode, 128 + signum, stderr)
        self.assertEqual(stdout, "")
        self.assertEqual(self.requests("turn/interrupt"), [{"threadId": "thread-1", "turnId": "turn-1"}])
        self.assertEqual([entry["argv"] for entry in self.entries() if "argv" in entry],
                         [["app-server", "daemon", "start"], ["app-server", "proxy"]])


if __name__ == "__main__":
    unittest.main()
