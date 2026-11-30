"""Expose OpenAI's Decisions endpoint as a stdio MCP tool."""

import os
from pathlib import Path
from typing import Annotated, Any, Literal

import httpx
from mcp.server import MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from mcp_types import ToolAnnotations
from pydantic import BaseModel, ConfigDict, Field, ValidationError, model_validator


MODEL = "gpt-6-luna"
ENDPOINT = "https://api.openai.com/v1/decisions"


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)


class ChoiceOption(StrictModel):
    value: str | bool
    description: str | None = None


class ScoreLevel(StrictModel):
    label: str
    description: str | None = None


class QuestionBase(StrictModel):
    name: Annotated[str, Field(min_length=1)]
    instructions: str | Annotated[list[dict[str, Any]], Field(min_length=1)]


class PredicateQuestion(QuestionBase):
    type: Literal["predicate"]


class ChoiceQuestion(QuestionBase):
    type: Literal["choice"]
    choices: Annotated[list[ChoiceOption], Field(min_length=2, max_length=255)]

    @model_validator(mode="after")
    def unique_choices(self):
        values = [(type(option.value), option.value) for option in self.choices]
        if len(set(values)) != len(values):
            raise ValueError("Choice values must be unique")
        return self


class ScoreQuestion(QuestionBase):
    type: Literal["score"]
    levels: Annotated[list[ScoreLevel], Field(min_length=2, max_length=10)]


Question = Annotated[
    PredicateQuestion | ChoiceQuestion | ScoreQuestion, Field(discriminator="type")
]


class DecisionRequest(StrictModel):
    input: str | list[dict[str, Any]]
    questions: Annotated[list[Question], Field(min_length=1, max_length=400)]
    prompt_cache_key: Annotated[str, Field(max_length=64)] | None = None

    @model_validator(mode="after")
    def unique_names(self):
        names = [question.name for question in self.questions]
        if len(set(names)) != len(names):
            raise ValueError("Question names must be unique")
        return self


def api_key() -> str:
    key = os.environ.get("OPENAI_API_KEY", "").strip()
    if not key:
        config_home = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
        path = Path(os.environ.get(
            "LUNA_DECISIONS_API_KEY_FILE", config_home / "luna-decisions/api-key"
        )).expanduser()
        try:
            key = path.read_text().strip()
        except FileNotFoundError:
            raise ToolError(
                "Set OPENAI_API_KEY or place an API key in "
                "$XDG_CONFIG_HOME/luna-decisions/api-key (default ~/.config/), "
                "or set LUNA_DECISIONS_API_KEY_FILE. ChatGPT login is not an API key."
            ) from None
        except (OSError, UnicodeError):
            raise ToolError("Cannot read the configured Decisions API key file") from None
    if not key or not key.isascii() or any(char.isspace() for char in key):
        raise ToolError("The Decisions API key must be a nonempty single token")
    return key


async def request_decision(request: DecisionRequest, client: httpx.AsyncClient) -> dict:
    headers = {"Authorization": f"Bearer {api_key()}"}
    for variable, header in (("OPENAI_ORG_ID", "OpenAI-Organization"),
                             ("OPENAI_PROJECT_ID", "OpenAI-Project")):
        if value := os.environ.get(variable):
            headers[header] = value
    payload = {"model": MODEL, **request.model_dump(exclude_none=True)}
    try:
        response = await client.post(ENDPOINT, headers=headers, json=payload)
        response.raise_for_status()
    except httpx.HTTPStatusError as exc:
        status = exc.response.status_code
        hint = {
            401: "Check the OpenAI API key.",
            403: "Check the project's access to Decisions and gpt-6-luna.",
            429: "Check API quota and rate limits before retrying.",
        }.get(status, "Check the request format or API availability before retrying.")
        # Response bodies can echo input data; never include them in diagnostics.
        raise ToolError(f"Decisions API returned HTTP {status}. {hint}") from None
    except httpx.TimeoutException:
        raise ToolError(
            "Decisions API timed out. The request may have been processed; it was not retried."
        ) from None
    except httpx.RequestError:
        raise ToolError("Cannot reach the Decisions API; the request was not retried") from None
    try:
        result = response.json()
    except ValueError:
        raise ToolError("Decisions API returned invalid JSON") from None
    if (not isinstance(result, dict) or not isinstance(result.get("answers"), list)
            or len(result["answers"]) != len(request.questions)):
        raise ToolError("Decisions API returned an unexpected answers payload")
    # Keep probabilities, confidence, refusals and usage exactly as returned.
    return result


mcp = MCPServer("luna-decisions", version="1", log_level="WARNING")


@mcp.tool(annotations=ToolAnnotations(read_only_hint=True, open_world_hint=True,
                                     idempotent_hint=False, destructive_hint=False))
async def luna_decide(
    input: str | list[dict[str, Any]],
    questions: Annotated[list[Question], Field(min_length=1, max_length=400)],
    prompt_cache_key: Annotated[str, Field(max_length=64)] | None = None,
) -> dict[str, Any]:
    """Evaluate shared evidence using gpt-6-luna through OpenAI Decisions API.

    Use for classification, routing and rubric-based scoring with bounded answers.
    Each question needs a unique name, instructions and type: predicate, choice
    (2-255 distinct choices with value/description), or score (2-10 ordered levels
    with label/description). Independent questions may share one request.
    Input is text or Decisions API messages/tool history. User message content
    can include input_text, input_image (URL/base64), and input_json parts.
    Return values include model estimates, not verified facts or execution results.
    This makes a billed API call and sends supplied evidence to OpenAI. It does
    not launch agents or execute selected actions. Credentials are configured
    outside the tool; do not include API keys in arguments.
    """
    try:
        request = DecisionRequest(input=input, questions=questions, prompt_cache_key=prompt_cache_key)
    except ValidationError as exc:
        messages = "; ".join(error["msg"] for error in exc.errors(include_input=False))
        raise ToolError(f"Invalid decision request: {messages}") from None
    async with httpx.AsyncClient(timeout=httpx.Timeout(30.0, connect=10.0),
                                follow_redirects=False) as client:
        return await request_decision(request, client)


if __name__ == "__main__":
    mcp.run(transport="stdio")
