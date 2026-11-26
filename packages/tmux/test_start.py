import contextlib
import io
import os
import subprocess
import unittest
from unittest.mock import patch

import start


class ShellStarted(Exception):
    pass


class StartTests(unittest.TestCase):
    def run_start(self, responses, environment=None):
        calls = []
        shells = []

        def run(argv, **kwargs):
            calls.append((argv, kwargs, dict(os.environ)))
            code, output, error = responses.pop(0)
            return subprocess.CompletedProcess(argv, code, output, error)

        def exec_shell(executable, argv, env):
            shells.append((executable, argv, dict(env)))
            raise ShellStarted

        env = {"TMUX": "stale", "TMUX_PANE": "%99", "SHELL": "/test/shell"}
        if environment is not None:
            env.update(environment)
            env = {key: value for key, value in env.items() if value is not None}
        with patch.dict(os.environ, env, clear=True), patch.object(start.sys, "argv", ["mux-start", "--fallback-shell", "/fallback/zsh"]), patch.object(start.subprocess, "run", side_effect=run), patch.object(start.os, "execvpe", side_effect=exec_shell):
            try:
                start.main()
            except ShellStarted:
                pass
        return calls, shells

    def test_no_server_or_sessions(self):
        for response in [(1, b"", b"no server running on /tmp/tmux\n"),
                         (1, b"", b"error connecting to /tmp/tmux (No such file or directory)\n"),
                         (1, b"", b"no sessions\n"), (0, b"", b"")]:
            with self.subTest(response=response):
                calls, shells = self.run_start([response])
                self.assertEqual(len(calls), 1)
                self.assertEqual(shells[0][1], ["/test/shell", "-i"])
                self.assertNotIn("TMUX", shells[0][2])
                self.assertNotIn("TMUX_PANE", shells[0][2])
                self.assertIn(start.FILTER, calls[0][0])
                self.assertNotIn("TMUX", calls[0][2])

    def test_shell_choice_and_cancellation(self):
        for code, output in [(0, b"Shell (without tmux)\0"), (1, b""), (130, b"")]:
            with self.subTest(code=code):
                calls, shells = self.run_start([(0, b"101/1000\t$1\twork\n", b""), (code, output, b"")])
                self.assertEqual(len(shells), 1)
                self.assertEqual(calls[1][1]["input"], b"Shell (without tmux)\0work ($1)\0")

    def test_selects_id_not_name_and_clears_environment(self):
        calls, shells = self.run_start([(0, b"101/1000\t$42\tweird : * ; $name\n", b""), (0, b"weird : * ; $name ($42)\0", b""), (0, b"", b"")])
        self.assertEqual(calls[2][0], ["tmux", "-N", "if-shell", "-F",
                                     "#{==:#{pid}/#{start_time},101/1000}",
                                     "attach-session -t '$42'", "run-shell 'exit 1'"])
        self.assertNotIn("TMUX", calls[2][2])
        self.assertNotIn("TMUX_PANE", calls[2][2])
        self.assertFalse(shells)

    def test_user_fzf_settings_cannot_override_the_choice(self):
        options = {"FZF_DEFAULT_OPTS": "--bind=esc:accept --print-query", "FZF_DEFAULT_OPTS_FILE": "/user/options"}
        calls, shells = self.run_start([(0, b"101/1000\t$1\twork\n", b""), (130, b"", b"")], options)
        for key, value in options.items():
            self.assertNotIn(key, calls[1][1]["env"])
            self.assertEqual(shells[0][2][key], value)
        self.assertEqual(calls[1][1]["env"]["SHELL"], "/test/shell")

    def test_unicode_line_separator_and_tab_in_name(self):
        name = "project\u2028nested\tname"
        calls, shells = self.run_start([(0, f"101/1000\t$1\t{name}\n".encode(), b""),
                                        (0, f"{name} ($1)\0".encode(), b""), (0, b"", b"")])
        self.assertEqual(calls[1][1]["input"], f"Shell (without tmux)\0{name} ($1)\0".encode())
        self.assertFalse(shells)

    def test_unexpected_chooser_failure(self):
        with self.assertRaises(subprocess.CalledProcessError):
            self.run_start([(0, b"101/1000\t$1\twork\n", b""), (2, b"", b"")])

    def test_unexpected_tmux_failure(self):
        with contextlib.redirect_stderr(io.StringIO()) as stderr:
            with self.assertRaises(subprocess.CalledProcessError):
                self.run_start([(1, b"", b"permission denied")])
        self.assertIn("permission denied", stderr.getvalue())

    def test_attach_failure_falls_back(self):
        with contextlib.redirect_stderr(io.StringIO()) as stderr:
            calls, shells = self.run_start([(0, b"101/1000\t$1\twork\n", b""), (0, b"work ($1)\0", b""), (1, b"", b"")])
        self.assertEqual(len(calls), 3)
        self.assertEqual(len(shells), 1)
        self.assertIn("could not attach", stderr.getvalue())

    def test_empty_or_unset_shell(self):
        for value in ("", None):
            with self.subTest(value=value):
                _, shells = self.run_start([(0, b"", b"")], {"SHELL": value})
                self.assertEqual(shells[0][1], ["/fallback/zsh", "-i"])


if __name__ == "__main__":
    unittest.main()
