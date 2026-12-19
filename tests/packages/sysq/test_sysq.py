import errno
import fcntl
import json
import os
from pathlib import Path
import pty
import select
import shlex
import shutil
import signal
import sqlite3
import stat
import subprocess
import tempfile
import termios
import time
import unittest


MODELS = "fast\nsmart\ncodex/other\n"
RESPONSE = {"answer": "Use pwd.", "commands": [], "needs_clarification": False}
FOLLOW_UP = b"Follow-up (Enter to close): "


class SysqTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="sysq-test-")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.log = self.root / "codex.jsonl"
        self.env = dict(os.environ, HOME=str(self.root), TMPDIR=str(self.root),
                        XDG_STATE_HOME=str(self.root / "state"),
                        XDG_RUNTIME_DIR=str(self.root / "runtime"),
                        XDG_CACHE_HOME=str(self.root / "cache"),
                        HISTDB_FILE=str(self.root / "missing-history"),
                        PATH=str(self.bin) + os.pathsep + os.environ["PATH"],
                        TEST_LOG=str(self.log), TEST_MODELS=MODELS,
                        TEST_RESPONSE=json.dumps(RESPONSE))
        for key in ("SYSQ_MODEL", "SYSQ_COMMAND_FILE", "BASH_ENV", "ENV", "WAYLAND_DISPLAY", "DISPLAY", "TMUX"):
            self.env.pop(key, None)
        source = Path(__file__).resolve().parent
        client = self.root / "codex_client.py"
        client.write_text("""
import argparse
import json
import os
from pathlib import Path
import signal
import sys

parser = argparse.ArgumentParser()
commands = parser.add_subparsers(dest='operation', required=True)
commands.add_parser('models')
reset = commands.add_parser('reset')
reset.add_argument('--session-file', type=Path, required=True)
ask = commands.add_parser('ask')
ask.add_argument('--session-file', type=Path, required=True)
ask.add_argument('--model', required=True)
for name in ('prompt', 'system', 'schema'):
    ask.add_argument(f'--{name}-file', type=Path, required=True)
ask.add_argument('--web', action='store_true')
ask.add_argument('--expected-thread-id')
ask.add_argument('--thread-id-file', type=Path)
args = parser.parse_args()
log_path = Path(os.environ['TEST_LOG'])
call = {'operation': args.operation}
if args.operation in ('ask', 'reset'):
    call['sessionFile'] = str(args.session_file)
if args.operation == 'ask':
    old_calls = log_path.read_text().splitlines() if log_path.exists() else []
    turn = sum(json.loads(old)['operation'] == 'ask' for old in old_calls)
    thread_id = (json.loads(args.session_file.read_text())['threadId']
                 if args.session_file.exists() else f'thread-{turn + 1}')
    if args.expected_thread_id and (not args.session_file.exists() or args.expected_thread_id != thread_id):
        sys.exit('conversation changed in another process')
    args.session_file.write_text(json.dumps({'threadId': thread_id}))
    if args.thread_id_file:
        args.thread_id_file.write_text(thread_id)
    archive = Path(os.environ['HOME']) / 'archive' / thread_id
    archive.parent.mkdir(exist_ok=True)
    with archive.open('a') as history:
        history.write(args.prompt_file.read_text())
    call.update(model=args.model, prompt=args.prompt_file.read_text(),
                system=args.system_file.read_text(), schema=args.schema_file.read_text(),
                web=args.web, threadId=thread_id, expectedThreadId=args.expected_thread_id)
with log_path.open('a') as log:
    log.write(json.dumps(call) + '\\n')
if args.operation == 'models':
    if os.environ.get('TEST_LIST_FAIL'):
        sys.exit(8)
    print(os.environ['TEST_MODELS'], end='')
elif args.operation == 'reset':
    args.session_file.unlink(missing_ok=True)
else:
    if os.environ.get('TEST_ASK_WAIT'):
        def cancelled(signum, _frame):
            Path(os.environ['TEST_LOG'] + '.signal').write_text(str(signum))
            sys.exit(128 + signum)
        for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            signal.signal(signum, cancelled)
        print('backend ready', file=sys.stderr, flush=True)
        signal.pause()
    if os.environ.get('TEST_ASK_FAIL'):
        print('backend failed', file=sys.stderr)
        sys.exit(9)
    if turn and 'TEST_FOLLOWUP_RESPONSE' in os.environ:
        print(os.environ['TEST_FOLLOWUP_RESPONSE'])
    else:
        print(os.environ['TEST_RESPONSE'])
""")
        script = (source / "sysq.sh").read_text()
        for name, path in (("codexClient", client),
                           ("responseSchema", source / "response-schema.json"),
                           ("skillPrompt", source / "skill" / "SKILL.md"),
                           ("zshIntegration", source / "sysq.zsh")):
            script = script.replace(f"@{name}@", str(path))
        self.script = self.root / "sysq"
        self.script.write_text(f"#!{shutil.which('bash')}\nset -o pipefail\n" + script)
        self.script.chmod(0o700)
        self.command = [shutil.which("bash"), "-euo", "pipefail", str(self.script)]
        self.model_file = self.root / "cache" / "sysq" / "model"
        self.session_file = self.root / "state" / "sysq" / "session.json"
        self.make_tool("codex", """
import sys
if sys.argv[1:] != ['--version']:
    sys.exit('unexpected Codex invocation')
print('codex-cli 0.99.0-test')
""")
        self.make_tool("gum", """
import os, sys
from pathlib import Path
args = sys.argv[1:]
if args[0] == '--version':
    print('test')
elif args[0] == 'filter':
    choices = sys.stdin.read().splitlines()
    Path(os.environ['TEST_LOG'] + '.filter').write_text('\\n'.join(choices))
    if os.environ.get('TEST_CANCEL'):
        sys.exit(130)
    print(os.environ.get('TEST_MODEL_SELECTION', choices[0]))
elif args[0] == 'write':
    if os.environ.get('TEST_CANCEL'):
        sys.exit(130)
    print(os.environ.get('TEST_QUESTION', 'where am I?'))
elif args[0] == 'choose':
    choices = sys.stdin.read().splitlines()
    Path(os.environ['TEST_LOG'] + '.choose').write_text('\\n'.join(choices))
    if os.environ.get('TEST_CANCEL'):
        sys.exit(130)
    print(os.environ.get('TEST_COMMAND_SELECTION', choices[0]))
elif args[0] == 'confirm':
    sys.exit(int(os.environ.get('TEST_CONFIRM_EXIT', '0')))
else:
    sys.exit(10)
""")

        for tool in ("wl-copy", "xclip", "tmux"):
            self.make_tool(tool, """
import json, os, sys
from pathlib import Path
name = Path(sys.argv[0]).name
with open(os.environ['TEST_LOG'] + '.clipboard-calls', 'a') as log:
    log.write(json.dumps([name, *sys.argv[1:]]) + '\\n')
if os.environ.get('TEST_CLIPBOARD_FAIL') == name:
    sys.exit(1)
Path(os.environ['TEST_LOG'] + '.clipboard').write_bytes(sys.stdin.buffer.read())
""")

    def make_tool(self, name, body):
        path = self.bin / name
        path.write_text(f"#!{shutil.which('python3')}\n" + body)
        path.chmod(0o755)

    def run_sysq(self, *args, input=""):
        return subprocess.run([*self.command, *args], input=input, env=self.env,
                              cwd=self.root, capture_output=True, text=True, timeout=10)

    def run_terminal(self, *args, interactions=()):
        master, slave = pty.openpty()
        termios.tcsetwinsize(slave, (40, 160))
        process = None
        output = bytearray()
        offset = step = 0
        deadline = time.monotonic() + 10
        try:
            process = subprocess.Popen([*self.command, *args], env=self.env,
                                       cwd=self.root, stdin=slave, stdout=slave,
                                       stderr=slave, start_new_session=True,
                                       preexec_fn=lambda: fcntl.ioctl(0, termios.TIOCSCTTY, 0))
            os.close(slave)
            slave = None
            while True:
                remaining = deadline - time.monotonic()
                self.assertGreater(remaining, 0, output.decode())
                ready, _, _ = select.select([master], [], [], remaining)
                self.assertTrue(ready, output.decode())
                try:
                    data = os.read(master, 4096)
                except OSError as error:
                    if error.errno == errno.EIO:
                        break
                    raise
                if not data:
                    break
                output.extend(data)
                if step < len(interactions):
                    marker, reply = interactions[step]
                    position = output.find(marker, offset)
                    if position >= 0:
                        self.assertIsNone(process.poll(), output.decode())
                        if callable(reply):
                            reply = reply()
                        os.write(master, reply)
                        offset = position + len(marker)
                        step += 1
            process.wait(timeout=2)
            self.assertEqual(step, len(interactions), output.decode())
            return subprocess.CompletedProcess(args, process.returncode, output.decode(), '')
        finally:
            if process is not None and process.poll() is None:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait()
            os.close(master)
            if slave is not None:
                os.close(slave)

    def run_zsh(self, interactions):
        if not shutil.which("zsh"):
            self.skipTest("Zsh is not available")
        self.env["ZDOTDIR"] = str(self.root)
        self.env["TERM"] = "xterm-256color"
        capture = self.root / "shell-buffer"
        (self.root / ".zshrc").write_text(
            "PS1='SYSQ_PROMPT> '\nRPROMPT=''\n"
            f'eval "$({shlex.quote(str(self.script))} init zsh)"\n'
            "_sysq_capture() {\n"
            f'  print -rn -- "$BUFFER" > {shlex.quote(str(capture))}\n'
            "  BUFFER=''\n  CURSOR=0\n  zle -M 'SYSQ_CAPTURED'\n}\n"
            "zle -N _sysq_capture\nbindkey '^G' _sysq_capture\n"
        )
        original = self.command
        try:
            self.command = [shutil.which("zsh"), "-d", "-i"]
            result = self.run_terminal(interactions=interactions)
        finally:
            self.command = original
        return result, capture.read_text() if capture.exists() else None

    def calls(self, operation=None):
        if not self.log.exists():
            return []
        calls = [json.loads(line) for line in self.log.read_text().splitlines()]
        return calls if operation is None else [call for call in calls if call['operation'] == operation]

    def operations(self):
        return [call["operation"] for call in self.calls()]

    def offer_command(self, command="pwd", risk="read-only"):
        self.env["TEST_RESPONSE"] = json.dumps(dict(RESPONSE, commands=[{
            "command": command, "description": "Suggested command", "risk": risk}]))

    def choices(self):
        return self.log.with_suffix(self.log.suffix + ".choose").read_text().splitlines()

    def assert_success(self, result):
        self.assertEqual(result.returncode, 0, result.stderr or result.stdout)

    def assert_same_thread(self, first, second):
        self.assertEqual(first["sessionFile"], second["sessionFile"])
        self.assertEqual(first["threadId"], second["threadId"])
        self.assertEqual(first["sessionFile"], str(self.session_file))

    def test_model_listing_and_doctor(self):
        result = self.run_sysq("models")
        self.assert_success(result)
        self.assertEqual(result.stdout, MODELS)
        result = self.run_sysq("doctor")
        self.assert_success(result)
        self.assertIn("codex: codex-cli 0.99.0-test", result.stdout)
        self.assertIn("not selected", result.stdout)
        self.assertIn("Thread ID: none", result.stdout)
        self.assertEqual(self.operations(), ["models", "models"])
        self.assertEqual((self.root / "cache/sysq/models").read_text(), MODELS)

    def test_noninteractive_requires_model(self):
        result = self.run_sysq("where am I?")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("choose a model", result.stderr)
        self.assertIn("fast", result.stderr)
        self.assertEqual(self.operations(), ["models"])

    def test_model_priority_and_backend_request(self):
        self.model_file.parent.mkdir(parents=True)
        self.model_file.write_text("openai-codex/codex/other\n")
        self.env["SYSQ_MODEL"] = "openai-codex/smart"
        self.assert_success(self.run_sysq("--model", "openai-codex/fast", "where am I?"))
        self.assert_success(self.run_sysq("where am I?"))
        del self.env["SYSQ_MODEL"]
        self.assert_success(self.run_sysq("where am I?"))
        calls = self.calls("ask")
        self.assertEqual([call["model"] for call in calls], ["fast", "smart", "codex/other"])
        first = calls[0]
        self.assertEqual(first["sessionFile"], str(self.session_file))
        self.assertIn("Working directory: " + str(self.root), first["prompt"])
        self.assertIn("Question:\n\nwhere am I?", first["prompt"])
        self.assertIn('"needs_clarification"', first["schema"])
        self.assertIn(first["schema"], first["system"])
        self.assertIn("Web access is disabled", first["system"])
        self.assertFalse(first["web"])

    def test_save_model_and_reuse(self):
        self.assert_success(self.run_sysq("model", "openai-codex/smart"))
        self.assertEqual(self.model_file.read_text(), "smart\n")
        self.assert_success(self.run_sysq("where am I?"))
        self.assertEqual(self.calls("ask")[0]["model"], "smart")
        result = self.run_sysq("context")
        self.assert_success(result)
        self.assertIn("Model: smart", result.stdout)
        self.assertIn("Thread ID: thread-1", result.stdout)
        self.assertEqual(self.operations(), ["models", "models", "ask"])

    def test_first_terminal_request_selects_and_saves_model(self):
        self.env["TEST_MODEL_SELECTION"] = "smart"
        self.assert_success(self.run_terminal("where am I?"))
        self.assertEqual(self.model_file.read_text(), "smart\n")
        self.assertEqual(self.operations(), ["models", "ask"])

    def test_model_command_reopens_selector(self):
        self.assert_success(self.run_sysq("model", "fast"))
        self.env["SYSQ_MODEL"] = "openai-codex/fast"
        self.env["TEST_MODEL_SELECTION"] = "codex/other"
        self.assert_success(self.run_terminal("model"))
        self.assertEqual(self.model_file.read_text(), "codex/other\n")
        self.assertEqual(self.operations(), ["models", "models"])

    def test_cancel_model_selection_does_not_ask(self):
        self.env["TEST_CANCEL"] = "1"
        self.assert_success(self.run_terminal("where am I?"))
        self.assertEqual(self.operations(), ["models"])
        self.assertFalse(self.model_file.exists())

    def test_model_ids_are_exact(self):
        for model in ("missing", "other", "SMART", "openai-codex/", "fast\ninvalid"):
            with self.subTest(model=model):
                result = self.run_sysq("--model", model, "where am I?")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("unavailable", result.stderr)
        self.assertFalse(self.calls("ask"))

    def test_model_catalog_failures(self):
        self.env["TEST_MODELS"] = ""
        result = self.run_sysq("--model", "fast", "where am I?")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("no available Codex models", result.stderr)
        self.assertEqual(self.run_sysq("models").stdout, "")
        self.env["TEST_LIST_FAIL"] = "1"
        result = self.run_sysq("models")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("could not list Codex models", result.stderr)
        self.assertEqual(self.operations(), ["models", "models", "models"])

    def test_session_persists_without_expiry_or_cache_and_resets_locally(self):
        self.assert_success(self.run_sysq("--model", "fast", "where am I?"))
        old_time = time.time() - 172800
        os.utime(self.session_file, (old_time, old_time))
        self.assert_success(self.run_sysq("--refresh", "--model", "fast", "where am I?"))
        first, second = self.calls("ask")
        self.assert_same_thread(first, second)
        self.assertNotIn("Recent conversation", second["prompt"])
        self.assertNotIn("Use pwd.", second["prompt"])
        self.assertEqual(stat.S_IMODE(self.session_file.parent.stat().st_mode), 0o700)
        self.assertEqual(stat.S_IMODE(self.session_file.stat().st_mode), 0o600)
        self.assert_success(self.run_sysq("new"))
        self.assertEqual(self.calls("reset"), [{"operation": "reset", "sessionFile": str(self.session_file)}])
        self.assertFalse(self.session_file.exists())
        self.assertTrue((self.root / "archive" / first["threadId"]).exists())
        self.assertIn("Thread ID: none", self.run_sysq("context").stdout)
        self.assert_success(self.run_sysq("--model", "fast", "where am I?"))
        self.assertNotEqual(self.calls("ask")[-1]["threadId"], first["threadId"])
        self.assertEqual(self.operations(), ["models", "ask", "models", "ask", "reset", "models", "ask"])

    def test_state_defaults_to_home_not_xdg_runtime(self):
        self.env["XDG_STATE_HOME"] = ""
        self.assert_success(self.run_sysq("--model", "fast", "where am I?"))
        path = self.root / ".local" / "state" / "sysq" / "session.json"
        self.assertEqual(self.calls("ask")[0]["sessionFile"], str(path))
        self.assertTrue(path.exists())
        self.assertFalse((self.root / "runtime").exists())

    def test_web_is_explicit(self):
        self.assert_success(self.run_sysq("--model", "fast", "where am I?"))
        self.assert_success(self.run_sysq("new"))
        self.assert_success(self.run_sysq("--web", "--model", "fast", "where am I?"))
        first, second = self.calls("ask")
        self.assertFalse(first["web"])
        self.assertTrue(second["web"])
        self.assertIn("Web search is enabled", second["system"])
        self.assertNotEqual(first["threadId"], second["threadId"])

    def history_fixture(self, commands):
        db = self.root / "history.db"
        self.env["HISTDB_FILE"] = str(db)
        with sqlite3.connect(db) as connection:
            connection.executescript("""
              create table history (id, command_id, place_id, exit_status, session, start_time);
              create table commands (id, argv);
              create table places (id, host, dir);
            """)
            connection.executemany("insert into places values (?, ?, ?)", [
                (1, os.uname().nodename, str(self.root)),
                (2, os.uname().nodename, str(self.root.parent)),
                (3, "different-host", str(self.root)),
            ])
            for i, (command, place, status, session) in enumerate(commands, start=1):
                connection.execute("insert into commands values (?, ?)", (i, command))
                connection.execute("insert into history values (?, ?, ?, ?, ?, 0)", (i, i, place, status, session))

    def test_history_context_omits_sensitive_and_multiline_commands(self):
        self.history_fixture([
            ("curl token=secret1 'Authorization: Bearer secret2' https://user:secret3@example.test", 1, 2, 1),
            ("curl -H 'Cookie: a=secret4; b=secret5'", 1, 2, 1),
            ("curl --password 'secret6 other half'", 1, 2, 1),
            ("curl https://user:secret7@example.test", 1, 2, 1),
            ("curl host\necho secret8", 1, 2, 1),
        ])
        self.assert_success(self.run_sysq("--model", "fast", "last"))
        self.assert_success(self.run_sysq("--model", "fast", "history", "curl"))
        last, history = [call["prompt"] for call in self.calls("ask")]
        self.assertIn("[non-printable command omitted]", last)
        self.assertEqual(history.count("[sensitive command omitted]"), 4)
        self.assertNotIn("secret", last + history)
        self.assertNotIn("other half", history)

    def test_history_is_local_and_queries_are_literal(self):
        self.env["HISTDB_SESSION"] = "0"
        self.history_fixture([
            ("printf '100% visible'", 1, 1, 0),
            ("echo other-session", 1, 0, 5),
            ("echo 100% wrong-directory", 2, 0, 0),
            ("echo 100% wrong-host", 3, 0, 0),
            ("echo 100% running", 1, None, 0),
            ("sysq last", 1, 0, 0),
        ])
        for args in [("last",), ("error", "failure"), ("history", "%"), ("history", "'100%")]:
            self.assert_success(self.run_sysq("--model", "fast", *args))
        prompts = [call["prompt"] for call in self.calls("ask")]
        self.assertEqual(len(prompts), 4)
        for prompt in prompts:
            self.assertIn("100% visible", prompt)
            for hidden in ["sysq last", "wrong-directory", "wrong-host", "other-session", "100% running"]:
                self.assertNotIn(hidden, prompt)
        self.assert_success(self.run_sysq("--model", "fast", "history", "other-session"))
        self.assertIn("echo other-session", self.calls("ask")[-1]["prompt"])
        self.env["HISTDB_SESSION"] = "invalid"
        self.assert_success(self.run_sysq("--model", "fast", "last"))
        self.assertNotIn("Relevant history entries", self.calls("ask")[-1]["prompt"])

    def test_zsh_passes_its_unexported_history_session(self):
        self.env.pop("HISTDB_SESSION", None)
        self.history_fixture([("echo current-tab", 1, 0, 2), ("echo wrong-tab", 1, 0, 3)])
        result, _ = self.run_zsh((
            (b"SYSQ_PROMPT> ", b"HISTDB_SESSION=2; sysq --model fast last\n"),
            (b"SYSQ_PROMPT> ", b"\x04"),
        ))
        self.assert_success(result)
        prompt = self.calls("ask")[-1]["prompt"]
        self.assertIn("echo current-tab", prompt)
        self.assertNotIn("echo wrong-tab", prompt)

    def test_interactive_follow_up_stays_in_thread(self):
        result = self.run_terminal("--model", "fast", interactions=(
            (FOLLOW_UP, b"what about relative paths?\n"), (FOLLOW_UP, b"\n")))
        self.assert_success(result)
        self.assertEqual(result.stdout.count("Use pwd."), 2)
        first, second = self.calls("ask")
        self.assert_same_thread(first, second)
        self.assertIn("Question:\n\nwhere am I?", first["prompt"])
        self.assertIn("Question:\n\nwhat about relative paths?", second["prompt"])
        self.assertIsNone(first["expectedThreadId"])
        self.assertEqual(second["expectedThreadId"], first["threadId"])
        self.assertEqual(self.operations(), ["models", "ask", "ask"])

    def test_external_reset_does_not_redirect_a_follow_up(self):
        def reset():
            self.assert_success(self.run_sysq("new"))
            return b"continue\n"
        result = self.run_terminal("--model", "fast", interactions=((FOLLOW_UP, reset),))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("conversation changed", result.stdout)
        self.assertEqual(len(self.calls("ask")), 1)

    def test_local_reset_clears_the_expected_thread(self):
        result = self.run_terminal("--model", "fast", interactions=(
            (FOLLOW_UP, b"/new\n"), (FOLLOW_UP, b"start again\n"), (FOLLOW_UP, b"\n")))
        self.assert_success(result)
        first, second = self.calls("ask")
        self.assertNotEqual(first["threadId"], second["threadId"])
        self.assertIsNone(second["expectedThreadId"])

    def test_signal_to_shell_is_forwarded_to_backend(self):
        self.env["TEST_ASK_WAIT"] = "1"
        for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
            with self.subTest(signal=signum):
                with subprocess.Popen([*self.command, "--model", "fast", "where am I?"], env=self.env,
                                      cwd=self.root, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE, start_new_session=True, text=True) as process:
                    try:
                        self.assertTrue(select.select([process.stderr], [], [], 5)[0])
                        self.assertEqual(process.stderr.readline().strip(), "backend ready")
                        process.send_signal(signum)
                        stdout, stderr = process.communicate(timeout=5)
                    finally:
                        if process.poll() is None:
                            os.killpg(process.pid, signal.SIGKILL)
                    self.assertEqual(process.returncode, 128 + signum, stdout + stderr)
                    self.assertEqual(Path(str(self.log) + ".signal").read_text(), str(signum))

    def test_command_menu_follow_up_supports_slash_modes(self):
        self.offer_command()
        self.env["TEST_FOLLOWUP_RESPONSE"] = json.dumps(dict(RESPONSE, answer="Follow-up answered."))
        self.env["TEST_COMMAND_SELECTION"] = "Ask a follow-up"
        result_file = self.root / "result"
        result_file.touch()
        result = self.run_terminal("--model", "fast", "explain", "--return-file", str(result_file), "pwd",
                                   interactions=((FOLLOW_UP, b"/teach tell me more\n"), (FOLLOW_UP, b"\n")))
        self.assert_success(result)
        self.assertEqual(self.choices(), ["[read-only] pwd — Suggested command", "Ask a follow-up", "Close"])
        self.assertEqual(result_file.read_text(), "")
        self.assertIn("Follow-up answered.", result.stdout)
        first, second = self.calls("ask")
        self.assert_same_thread(first, second)
        self.assertIn("Mode: explain", first["prompt"])
        self.assertIn("Mode: ask", second["prompt"])
        self.assertIn("Answer detail: teach", second["prompt"])
        self.assertIn("Question:\n\ntell me more", second["prompt"])

    def test_command_menu_close(self):
        self.offer_command()
        self.env["TEST_COMMAND_SELECTION"] = "Close"
        result = self.run_terminal("--model", "fast")
        self.assert_success(result)
        self.assertEqual(self.operations(), ["models", "ask"])
        self.assertNotIn(FOLLOW_UP.decode(), result.stdout)

    def test_widget_answer_without_commands_closes_on_eof(self):
        result_file = self.root / "result"
        result_file.touch()
        result = self.run_terminal("--model", "fast", "explain", "--return-file", str(result_file), "pwd",
                                   interactions=((FOLLOW_UP, b"\x04"),))
        self.assert_success(result)
        self.assertIn("Use pwd.", result.stdout)
        self.assertEqual(result_file.read_text(), "")

    def test_widget_answer_can_be_dismissed_with_ctrl_c(self):
        result_file = self.root / "result"
        result_file.touch()
        result = self.run_terminal("--model", "fast", "--return-file", str(result_file), "where am I?",
                                   interactions=((FOLLOW_UP, b"\x03"),))
        self.assertEqual(result.returncode, 130, result.stdout)
        self.assertIn("Use pwd.", result.stdout)
        self.assertEqual(result_file.read_text(), "")
        self.assertTrue(self.session_file.exists())

    def test_explicit_and_noninteractive_requests_do_not_wait(self):
        result_file = self.root / "result"
        result_file.touch()
        for result in (self.run_terminal("--model", "fast", "where am I?"),
                       self.run_sysq("--model", "fast", "--return-file", str(result_file), "where am I?")):
            self.assert_success(result)
            self.assertIn("Use pwd.", result.stdout)
            self.assertNotIn(FOLLOW_UP.decode(), result.stdout)

    @unittest.skipUnless(shutil.which("gum"), "Gum is not available")
    def test_terminal_backend_does_not_emit_capability_queries(self):
        (self.bin / "gum").unlink()
        (self.bin / "gum").symlink_to(shutil.which("gum"))
        result = self.run_terminal("--model", "fast", "where am I?")
        self.assert_success(result)
        self.assertIn("Use pwd.", result.stdout)
        self.assertIn("Ctrl-C", result.stdout)
        self.assertNotIn("\x1b[?2026$p", result.stdout)
        self.assertNotIn("\x1b[?2027$p", result.stdout)

    def test_interactive_local_context_and_new(self):
        self.env["TEST_QUESTION"] = "/context"
        result = self.run_terminal(interactions=((FOLLOW_UP, b"/new\n"), (FOLLOW_UP, b"\n")))
        self.assert_success(result)
        self.assertIn("Thread ID: none", result.stdout)
        self.assertIn("Started a new sysq session.", result.stdout)
        self.assertEqual(self.operations(), ["reset"])

    def test_empty_and_cancelled_question_do_not_call_backend(self):
        self.env["TEST_CANCEL"] = "1"
        result = self.run_terminal("--model", "fast")
        self.assertEqual(result.returncode, 130, result.stdout)
        self.assertNotIn(FOLLOW_UP.decode(), result.stdout)
        del self.env["TEST_CANCEL"]
        self.env["TEST_QUESTION"] = "  "
        self.assert_success(self.run_terminal())
        self.assert_success(self.run_sysq())
        self.assertEqual(self.operations(), [])

    def test_direct_command_fills_next_zsh_prompt_without_execution(self):
        sentinel = self.root / "must-not-execute"
        command = f"printf '%s' \"$(touch {sentinel})\"\nprintf 'second line'"
        self.offer_command(command)
        for invocation in (b"sysq --model fast suggest a command\n", b"sysq --model fast\n"):
            with self.subTest(invocation=invocation):
                result, buffer = self.run_zsh((
                    (b"SYSQ_PROMPT> ", invocation),
                    (b"SYSQ_PROMPT> ", b"\x07"),
                    (b"SYSQ_CAPTURED", b"\x04"),
                ))
                self.assert_success(result)
                self.assertEqual(buffer, command)
                self.assertFalse(sentinel.exists())
                self.assertNotIn(FOLLOW_UP.decode(), result.stdout)
                self.assertEqual(list(self.root.glob("sysq-result.*")), [])

    @unittest.skipUnless(os.environ.get("SYSQ_TEST_EXECUTABLE"), "Built sysq is not available")
    def test_packaged_selection_fills_zsh_with_real_gum(self):
        from test_codex_client import FAKE_CODEX

        sentinel = self.root / "must-not-execute"
        command = f"printf '%s' \"$(touch {sentinel})\"\nprintf 'second line'"
        self.offer_command(command)
        self.make_tool("codex", FAKE_CODEX)
        self.env.update(TEST_ROOT=str(self.root), TEST_SCENARIO="normal",
                        TEST_ANSWER=self.env["TEST_RESPONSE"], TEST_MCP_SECRET="test-only",
                        CODEX_HOME=str(self.root / "codex-home"))
        self.env.pop("SYSQ_CODEX_SOCKET", None)
        self.script = Path(os.environ["SYSQ_TEST_EXECUTABLE"])
        result, buffer = self.run_zsh((
            (b"SYSQ_PROMPT> ", b"sysq --model first suggest a command\n"),
            (b"Select a command", b"\r"),
            (b"SYSQ_PROMPT> ", b"\x07"),
            (b"SYSQ_CAPTURED", b"\x04"),
        ))
        self.assert_success(result)
        self.assertEqual(buffer, command)
        self.assertFalse(sentinel.exists())
        self.assertTrue((self.root / "codex.jsonl").exists())
        self.assertFalse(Path(str(self.log) + ".choose").exists())
        self.assertEqual(list(self.root.glob("sysq-result.*")), [])

    def test_tmux_popup_preserves_shell_history_scope(self):
        self.env["TMUX"] = "mock"
        self.env.pop("HISTDB_SESSION", None)
        self.make_tool("tmux", """
import json, os, sys
from pathlib import Path
Path(os.environ["TEST_LOG"] + ".popup").write_text(json.dumps(sys.argv[1:]))
""")
        result, _ = self.run_zsh((
            (b"SYSQ_PROMPT> ", b"HISTDB_SESSION=5\n"),
            (b"SYSQ_PROMPT> ", b"?"),
            (b"SYSQ_PROMPT> ", b"\x04"),
        ))
        self.assert_success(result)
        args = json.loads(Path(str(self.log) + ".popup").read_text())
        self.assertEqual(args[args.index("-d") + 1], str(self.root))
        scope = [args[i + 1] for i, flag in enumerate(args) if flag == "-e"]
        self.assertIn("HISTDB_SESSION=5", scope)
        self.assertIn(f"HISTDB_FILE={self.env['HISTDB_FILE']}", scope)
        self.assertIn(f"SYSQ_HISTORY_HOST={os.uname().nodename}", scope)

    def test_widget_still_fills_current_zsh_buffer(self):
        self.offer_command("printf 'selected'")
        self.env["TMPDIR"] = str(self.root)
        result, buffer = self.run_zsh((
            (b"SYSQ_PROMPT> ", b"?"),
            (b"SYSQ_PROMPT> ", b"\x07"),
            (b"SYSQ_CAPTURED", b"\x04"),
        ))
        self.assert_success(result)
        self.assertEqual(buffer, "printf 'selected'")
        self.assertEqual(list(self.root.glob("sysq-result.*")), [])

    def test_cancelled_selection_does_not_fill_next_zsh_prompt(self):
        self.offer_command("touch must-not-execute", risk="destructive")
        self.env["TEST_CONFIRM_EXIT"] = "1"
        result, buffer = self.run_zsh((
            (b"SYSQ_PROMPT> ", b"sysq --model fast suggest a command\n"),
            (b"SYSQ_PROMPT> ", b"\x07"),
            (b"SYSQ_CAPTURED", b"\x04"),
        ))
        self.assert_success(result)
        self.assertEqual(buffer, "")
        self.assertFalse(Path(str(self.log) + ".clipboard").exists())

    def test_selected_command_copies_to_available_clipboard(self):
        command = "printf '%s' '$HOME'\nprintf 'next line'"
        self.offer_command(command)
        cases = (
            ({"WAYLAND_DISPLAY": "wayland-test"}, ["wl-copy"]),
            ({"DISPLAY": ":test"}, ["xclip", "-selection", "clipboard", "-in"]),
            ({"TMUX": "test-server"}, ["tmux", "load-buffer", "-w", "-"]),
            ({"WAYLAND_DISPLAY": "wayland-test", "DISPLAY": ":test", "TEST_CLIPBOARD_FAIL": "wl-copy"},
             ["xclip", "-selection", "clipboard", "-in"]),
        )
        for environment, expected in cases:
            with self.subTest(environment=environment):
                for name in ("WAYLAND_DISPLAY", "DISPLAY", "TMUX", "TEST_CLIPBOARD_FAIL"):
                    self.env.pop(name, None)
                self.env.update(environment)
                result = self.run_terminal("--model", "fast", "suggest a command")
                self.assert_success(result)
                self.assertIn("Copied to", result.stdout)
                self.assertEqual(Path(str(self.log) + ".clipboard").read_text(), command)
                calls = Path(str(self.log) + ".clipboard-calls").read_text().splitlines()
                self.assertEqual(json.loads(calls[-1]), expected)

    def test_clipboard_failure_still_returns_selected_command(self):
        self.offer_command("pwd")
        self.env.update(WAYLAND_DISPLAY="wayland-test", TEST_CLIPBOARD_FAIL="wl-copy")
        result = self.run_terminal("--model", "fast", "suggest a command")
        self.assert_success(result)
        self.assertIn("Clipboard unavailable", result.stdout)
        self.assertIn("pwd", result.stdout)
        self.assertFalse(Path(str(self.log) + ".clipboard").exists())

    def test_noninteractive_shell_does_not_use_zle_result_channel(self):
        self.env["SYSQ_MODEL"] = "fast"
        if not shutil.which("zsh"):
            self.skipTest("Zsh is not available")
        result = subprocess.run([shutil.which("zsh"), "-f", "-c",
                                 f'eval "$({shlex.quote(str(self.script))} init zsh)"; sysq "where am I?"'],
                                cwd=self.root, env=self.env, capture_output=True, text=True, timeout=10)
        self.assert_success(result)
        self.assertIn("Use pwd.", result.stdout)

    def test_widget_command_selection_returns_without_running(self):
        command = f"touch {self.root / 'must-not-exist'}"
        self.offer_command(command, "changes-files")
        result_file = self.root / "result"
        result_file.touch()
        result = self.run_terminal("--model", "fast", "--return-file", str(result_file), "create a file")
        self.assert_success(result)
        self.assertEqual(result_file.read_text(), command)
        self.assertNotIn(FOLLOW_UP.decode(), result.stdout)
        self.assertFalse((self.root / "must-not-exist").exists())

    def test_multiline_command_is_one_label_and_returns_verbatim(self):
        command = "printf '%s\\n' a\nprintf '%s\\n' b"
        self.offer_command(command)
        result_file = self.root / "result"
        result = self.run_terminal("--model", "fast", "--return-file", str(result_file), "print a and b")
        self.assert_success(result)
        self.assertEqual(len(self.choices()), 3)
        self.assertEqual(result_file.read_text(), command)

    def test_explicit_tty_command_selection_is_one_shot(self):
        self.offer_command()
        result = self.run_terminal("--model", "fast", "where am I?")
        self.assert_success(result)
        self.assertEqual(self.choices(), ["[read-only] pwd — Suggested command"])
        self.assertTrue(result.stdout.endswith("pwd\r\n"), result.stdout)
        self.assertNotIn(FOLLOW_UP.decode(), result.stdout)

    def test_destructive_command_declined_does_not_fill_buffer(self):
        self.offer_command("rm -- example", "destructive")
        self.env["TEST_CONFIRM_EXIT"] = "1"
        result_file = self.root / "result"
        result_file.touch()
        result = self.run_terminal("--model", "fast", "--return-file", str(result_file), "delete example")
        self.assert_success(result)
        self.assertEqual(result_file.read_text(), "")

    def test_explain_stdin_and_command_labels(self):
        self.offer_command()
        result = self.run_sysq("--model", "fast", "explain", input="pwd")
        self.assert_success(result)
        self.assertIn("[read-only] pwd", result.stdout)
        self.assertIn("Explain this command. Do not execute it:\n\npwd", self.calls("ask")[0]["prompt"])

    def test_invalid_responses(self):
        invalid_risk = dict(RESPONSE, commands=[{
            "command": "rm", "description": "Delete", "risk": "unknown"}])
        for response in ("not json", "{}", "", json.dumps(invalid_risk), (json.dumps(RESPONSE) + "\n") * 2):
            with self.subTest(response=response):
                self.env["TEST_RESPONSE"] = response
                result = self.run_sysq("--model", "fast", "where am I?")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("Codex returned", result.stderr)

    def test_backend_failure_preserves_thread_and_does_not_wait(self):
        self.env["TEST_ASK_FAIL"] = "1"
        result = self.run_terminal("--model", "fast", "--return-file", str(self.root / "result"), "where am I?")
        self.assertEqual(result.returncode, 9, result.stdout)
        self.assertIn("backend failed", result.stdout)
        self.assertNotIn(FOLLOW_UP.decode(), result.stdout)
        self.assertTrue(self.session_file.exists())
        del self.env["TEST_ASK_FAIL"]
        self.assert_success(self.run_sysq("--model", "fast", "try again"))
        self.assert_same_thread(*self.calls("ask"))


if __name__ == "__main__":
    unittest.main()
