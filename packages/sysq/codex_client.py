import argparse
from collections import deque
from contextlib import contextmanager, suppress
import fcntl
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import tempfile
import time

import websocket


class ClientError(Exception):
    pass


class Cancelled(BaseException):
    def __init__(self, signum):
        self.signum = signum


def cancel(signum, _frame):
    raise Cancelled(signum)


class CodexClient:
    def __init__(self):
        self.process = None
        self.connection = None
        self.stderr = tempfile.TemporaryFile()
        self.events = deque()
        self.next_id = 0
        self.thread_id = None
        self.turn_id = None
        self.pending_turn = None

    def __enter__(self):
        try:
            socket_path = os.environ.get("SYSQ_CODEX_SOCKET")
            if not socket_path:
                result = subprocess.run(
                    ["codex", "app-server", "daemon", "start"],
                    stdout=self.stderr,
                    stderr=self.stderr,
                    timeout=60,
                    start_new_session=True,
                )
                if result.returncode:
                    raise ClientError("could not start Codex daemon; run codex app-server daemon start")
            command = ["codex", "app-server", "proxy"]
            if socket_path:
                command.extend(["--sock", socket_path])
            parent, child = socket.socketpair()
            try:
                self.process = subprocess.Popen(
                    command,
                    stdin=child,
                    stdout=child,
                    stderr=self.stderr,
                    start_new_session=True,
                )
                child.close()
                self.connection = websocket.create_connection(
                    "ws://localhost/rpc",
                    socket=parent,
                    timeout=60,
                    suppress_origin=True,
                    enable_multithread=False,
                )
            except BaseException:
                parent.close()
                raise
            finally:
                child.close()
            self.request(
                "initialize",
                {"clientInfo": {"name": "sysq", "title": "sysq", "version": "1"}},
            )
            self.send({"method": "initialized"})
            return self
        except BaseException:
            self.close()
            raise

    def __exit__(self, *_):
        self.close()

    def close(self):
        if self.process is not None:
            if self.thread_id and self.process.poll() is None:
                with suppress(Exception, KeyboardInterrupt, Cancelled):
                    self.request("thread/unsubscribe", {"threadId": self.thread_id}, timeout=2)
            if self.connection is not None:
                self.connection.shutdown()
            if self.process.poll() is None:
                self.process.terminate()
                try:
                    self.process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    self.process.kill()
                    self.process.wait()
        self.stderr.close()

    def send(self, message):
        try:
            self.connection.send(json.dumps(message))
        except (websocket.WebSocketException, OSError) as error:
            raise ClientError("Codex proxy disconnected") from error

    def receive(self, deadline):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise ClientError("timed out waiting for Codex")
        self.connection.settimeout(remaining)
        try:
            data = self.connection.recv()
        except websocket.WebSocketTimeoutException as error:
            raise ClientError("timed out waiting for Codex") from error
        except (websocket.WebSocketException, OSError) as error:
            raise ClientError("Codex proxy disconnected; check codex app-server daemon start") from error
        if not data:
            raise ClientError("Codex proxy disconnected")
        if len(data) > 16 * 1024 * 1024:
            raise ClientError("Codex response exceeded the size limit")
        try:
            message = json.loads(data)
        except (ValueError, UnicodeDecodeError) as error:
            raise ClientError("invalid JSON from Codex proxy") from error
        if not isinstance(message, dict):
            raise ClientError("invalid message from Codex proxy")
        if "method" in message and "id" in message:
            self.deny_request(message)
            return None
        return message

    def deny_request(self, message):
        method = message["method"]
        results = {
            "item/commandExecution/requestApproval": {"decision": "decline"},
            "item/fileChange/requestApproval": {"decision": "decline"},
            "item/permissions/requestApproval": {"permissions": {}, "scope": "turn"},
            "item/tool/requestUserInput": {"answers": {}},
            "item/tool/call": {"contentItems": [], "success": False},
            "mcpServer/elicitation/request": {"action": "decline"},
            "execCommandApproval": {"decision": "abort"},
            "applyPatchApproval": {"decision": "abort"},
        }
        if method in results:
            self.send({"id": message["id"], "result": results[method]})
        else:
            self.send({"id": message["id"], "error": {"code": -32601, "message": "Unsupported by sysq"}})

    def request(self, method, params, timeout=60):
        self.next_id += 1
        request_id = self.next_id
        if method == "turn/start":
            self.pending_turn = request_id
        self.send({"id": request_id, "method": method, "params": params})
        return self.response(request_id, time.monotonic() + timeout)

    def response(self, request_id, deadline):
        while True:
            message = self.receive(deadline)
            if message is None:
                continue
            if message.get("id") == request_id:
                if "error" in message:
                    if request_id == self.pending_turn:
                        self.pending_turn = None
                    raise ClientError(str(message["error"].get("message", "Codex request failed")))
                return message.get("result", {})
            if "method" in message:
                self.events.append(message)

    def interrupt(self):
        with suppress(Exception, KeyboardInterrupt, Cancelled):
            if not self.turn_id and self.pending_turn is not None:
                result = self.response(self.pending_turn, time.monotonic() + 5)
                self.turn_id = result["turn"]["id"]
            if self.thread_id and self.turn_id:
                self.request(
                    "turn/interrupt",
                    {"threadId": self.thread_id, "turnId": self.turn_id},
                    timeout=5,
                )

    def wait_for_turn(self, timeout=600):
        deadline = time.monotonic() + timeout
        messages = {}
        while True:
            event = self.events.popleft() if self.events else self.receive(deadline)
            if not event:
                continue
            params = event.get("params", {})
            if params.get("threadId") != self.thread_id:
                continue
            method = event.get("method")
            if method == "item/completed" and params.get("turnId") == self.turn_id:
                item = params.get("item", {})
                if item.get("type") == "agentMessage":
                    messages[item["id"]] = item
            if method != "turn/completed" or params.get("turn", {}).get("id") != self.turn_id:
                continue
            turn = params["turn"]
            if turn.get("status") != "completed":
                error = turn.get("error") or {}
                raise ClientError(error.get("message") or f"Codex turn {turn.get('status', 'failed')}")
            for item in turn.get("items", []):
                if item.get("type") == "agentMessage":
                    messages[item["id"]] = item
            final = [item for item in messages.values() if item.get("phase") == "final_answer"]
            if not final:
                final = [item for item in messages.values() if item.get("phase") is None]
            if not final:
                raise ClientError("Codex completed without a final answer")
            try:
                answer = json.loads(final[-1]["text"])
            except (ValueError, KeyError) as error:
                raise ClientError("Codex returned an invalid structured answer") from error
            if not isinstance(answer, dict):
                raise ClientError("Codex returned an invalid structured answer")
            return answer


@contextmanager
def session_lock(path):
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    os.chmod(path.parent, 0o700)
    lock_path = path.with_name(path.name + ".lock")
    fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o600)
    with os.fdopen(fd, "w") as lock:
        os.fchmod(lock.fileno(), 0o600)
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise ClientError("another sysq request is using this conversation") from error
        yield


def load_session(path):
    if not path.exists():
        return None
    try:
        session = json.loads(path.read_text())
        if (
            not isinstance(session, dict)
            or session.get("version") != 1
            or not isinstance(session.get("threadId"), str)
            or not session["threadId"]
            or not isinstance(session.get("web"), bool)
        ):
            raise ValueError()
        return session
    except (ValueError, OSError) as error:
        raise ClientError("invalid session file; use sysq new to start a new conversation") from error


def save_session(path, session):
    fd, temporary = tempfile.mkstemp(prefix=".session-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as output:
            json.dump(session, output)
            output.write("\n")
            output.flush()
            os.fsync(output.fileno())
        os.replace(temporary, path)
    finally:
        with suppress(FileNotFoundError):
            os.unlink(temporary)


def thread_config(client, cwd, web):
    config = client.request("config/read", {"cwd": cwd, "includeLayers": False}).get("config", {})
    overrides = {
        "features.plugins": False,
        "features.hooks": False,
        "features.multi_agent": False,
        "project_doc_max_bytes": 0,
        "web_search": "live" if web else "disabled",
    }
    servers = config.get("mcp_servers", {})
    if not isinstance(servers, dict):
        raise ClientError("unexpected Codex MCP configuration")
    for name in servers:
        if not re.fullmatch(r"[A-Za-z0-9_-]+", name):
            raise ClientError("cannot safely disable an MCP server with a nonstandard name")
        overrides[f"mcp_servers.{name}.enabled"] = False
    return overrides


def ask(args):
    path = Path(args.session_file).expanduser().absolute()
    endpoint = os.environ.get("SYSQ_CODEX_SOCKET") or str(
        Path(os.environ.get("CODEX_HOME", "~/.codex")).expanduser().absolute()
    )
    with session_lock(path):
        session = load_session(path)
        if args.expected_thread_id and (not session or session["threadId"] != args.expected_thread_id):
            raise ClientError("conversation changed in another process; reopen sysq or use /new")
        if session and session.get("endpoint") != endpoint:
            raise ClientError("Codex endpoint changed; use sysq new before changing CODEX_HOME or SYSQ_CODEX_SOCKET")
        if session and session["web"] != args.web:
            raise ClientError("web search mode changed; use sysq new before changing --web for this conversation")
        prompt = Path(args.prompt_file).read_text()
        system = Path(args.system_file).read_text()
        schema = json.loads(Path(args.schema_file).read_text())
        cwd = os.getcwd()
        with CodexClient() as client:
            params = {
                "model": args.model.removeprefix("openai-codex/"),
                "cwd": cwd,
                "approvalPolicy": "never",
                "sandbox": "read-only",
                "developerInstructions": system,
                "config": thread_config(client, cwd, args.web),
            }
            if session:
                params["threadId"] = session["threadId"]
                params["excludeTurns"] = True
            result = client.request("thread/resume" if session else "thread/start", params)
            thread = result["thread"]
            client.thread_id = thread["id"]
            if session and client.thread_id != session["threadId"]:
                raise ClientError("Codex resumed an unexpected conversation")
            save_session(path, {"version": 1, "threadId": client.thread_id, "web": args.web, "endpoint": endpoint})
            sandbox = result.get("sandbox", {})
            if (
                result.get("approvalPolicy") != "never"
                or sandbox.get("type") != "readOnly"
                or sandbox.get("networkAccess", False) is not False
            ):
                raise ClientError("Codex did not apply the required read-only sandbox; use sysq new")
            if thread.get("status", {}).get("type") == "active":
                raise ClientError("this Codex conversation already has an active turn; retry when it finishes")
            try:
                result = client.request(
                    "turn/start",
                    {
                        "threadId": client.thread_id,
                        "input": [{"type": "text", "text": prompt}],
                        "model": params["model"],
                        "cwd": cwd,
                        "approvalPolicy": "never",
                        "sandboxPolicy": {"type": "readOnly", "networkAccess": False},
                        "outputSchema": schema,
                    },
                )
                client.turn_id = result["turn"]["id"]
                client.pending_turn = None
                answer = client.wait_for_turn()
            except BaseException:
                client.interrupt()
                raise
            if args.thread_id_file:
                Path(args.thread_id_file).write_text(client.thread_id)
            return answer


def models():
    with CodexClient() as client:
        cursor = None
        seen = set()
        cursors = set()
        while True:
            params = {"limit": 100}
            if cursor:
                params["cursor"] = cursor
            result = client.request("model/list", params)
            for model in result.get("data", []):
                model_id = model.get("id")
                if isinstance(model_id, str) and model_id not in seen:
                    print(model_id)
                    seen.add(model_id)
            next_cursor = result.get("nextCursor")
            if not next_cursor:
                break
            if next_cursor in cursors:
                raise ClientError("Codex repeated its model catalog cursor")
            cursors.add(next_cursor)
            cursor = next_cursor


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser()
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("models")
    reset = commands.add_parser("reset")
    reset.add_argument("--session-file", required=True)
    request = commands.add_parser("ask")
    for name in ("session-file", "model", "prompt-file", "system-file", "schema-file"):
        request.add_argument("--" + name, required=True)
    request.add_argument("--web", action="store_true")
    request.add_argument("--expected-thread-id")
    request.add_argument("--thread-id-file")
    args = parser.parse_args()
    for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(signum, cancel)
    try:
        if args.command == "models":
            models()
        elif args.command == "reset":
            path = Path(args.session_file).expanduser().absolute()
            with session_lock(path):
                path.unlink(missing_ok=True)
        else:
            print(json.dumps(ask(args), ensure_ascii=False))
        return 0
    except Cancelled as error:
        return 128 + error.signum
    except KeyboardInterrupt:
        return 130
    except (ClientError, OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired, websocket.WebSocketException) as error:
        print(f"sysq: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
