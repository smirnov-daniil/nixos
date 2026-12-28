import os
import pathlib
import subprocess
import tempfile
import unittest

from test_history import Terminal


class Scope(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="shell scope ")
        self.addCleanup(tmp.cleanup)
        self.cwd = pathlib.Path(tmp.name)
        self.local = self.cwd / ".local/bin"
        self.project = self.cwd / "project & tools/bin"
        for root in (self.local, self.project):
            root.mkdir(parents=True)
            for name in ("devenv", "sqlite3", "fzf", "jj"):
                (root / name).touch(mode=0o755)
        self.shell = os.environ["ZSH_TEST_WRAPPER"]
        self.env = dict(HOME=tmp.name, PATH=os.environ["PATH"], TERM="xterm-256color",
                        LANG="C.UTF-8", SHELL="/login/sh", EDITOR="my editor",
                        MANPAGER="my pager", MANROFFOPT="-Z", WRAPPER=self.shell)

    def test_child(self):
        for exe in (self.shell, os.environ["OTHER_SHELL"]):
            for flag in ("-c", "-lc"):
                with self.subTest(exe=exe, flag=flag):
                    output = subprocess.check_output(
                        [exe, flag, 'command -v jj; printenv SHELL EDITOR MANPAGER MANROFFOPT; '
                         'printenv FZF_DEFAULT_OPTS NH_FLAKE JJUI_CONFIG_DIR JJ_CONFIG GIT_CONFIG_GLOBAL || :'],
                        env=self.env, cwd=self.cwd, text=True)
                    self.assertEqual(output.splitlines(), [str(self.local / "jj"), "/login/sh",
                                                         "my editor", "my pager", "-Z"])
        self.assertFalse((self.cwd / ".zsh_history").exists())

    def test_fresh_project(self):
        inherited = self.cwd / "old/bin"
        inherited.mkdir(parents=True)
        for name in ("rg", "devenv"):
            (inherited / name).touch(mode=0o755)
        (self.project / "devenv").unlink()
        env = dict(self.env, DEVENV_ROOT=str(self.project.parent), DEVENV_PROFILE=str(self.project.parent),
                   PATH=f"{self.project}:{inherited}:{self.env['PATH']}")
        for exe in (self.shell, os.environ["OTHER_SHELL"]):
            with self.subTest(exe=exe):
                rows = subprocess.check_output(
                    [exe, "-c", "command -v jj; command -v devenv; command -v rg"],
                    env=env, cwd=self.cwd, text=True).splitlines()
                self.assertEqual(rows[:2], [str(self.project / "jj"), str(self.local / "devenv")])
                self.assertTrue(rows[2].startswith("/nix/store/"), rows)

    def test_nested_bundle(self):
        for exe in (self.shell, os.environ["OTHER_SHELL"]):
            with self.subTest(exe=exe):
                path = subprocess.check_output([exe, "-c", "printenv PATH"], env=self.env, text=True).strip()
                tool = subprocess.check_output([exe, "-c", "command -v rg"], env=self.env, text=True).strip()
                old_bin = self.cwd / "old-rg/bin"
                old_bin.mkdir(parents=True, exist_ok=True)
                (old_bin / "rg").touch(mode=0o755)
                old = path.replace(str(pathlib.Path(tool).parent), str(old_bin))
                actual = subprocess.check_output([exe, "-c", "command -v rg"], env=dict(self.env, PATH=old), text=True)
                self.assertEqual(actual.strip(), tool)

    def test_shared_tool(self):
        env = dict(self.env, DEVENV_ROOT=str(self.project.parent),
                   PATH=f"{self.project}:{self.env['PATH']}")
        output = subprocess.check_output(
            [self.shell, "-c", 'unset DEVENV_ROOT; path=(${commands[rg]:h} $path); '
             'command -v jj; "$WRAPPER" -c "command -v jj"'],
            env=env, cwd=self.cwd, text=True)
        self.assertEqual(output.splitlines(), [str(self.project / "jj")] * 2)

    def test_project(self):
        self.env.update(FZF_DEFAULT_OPTS="--reverse", FZF_CTRL_T_COMMAND="personal",
                        FZF_CTRL_T_OPTS="--no-sort")
        term = Terminal(self)
        term.send('saved=$PATH; probe() { for x in devenv sqlite3 fzf jj; do command -v "$x"; done; '
                  'printenv FZF_DEFAULT_OPTS FZF_CTRL_T_COMMAND FZF_CTRL_T_OPTS; }\n')
        for i, root in enumerate([self.local, self.project, self.local, self.project, self.local]):
            dest = self.cwd / str(i)
            term.send(('export DEVENV_ROOT=$PWD PATH="$PWD/project & tools/bin:$saved"' if root == self.project
                       else 'unset DEVENV_ROOT; PATH=$saved') + '\n')
            term.send(f'{{ probe; "$WRAPPER" -c \'command -v jj; print -r -- "$PATH"\'; '
                      f'print -r -- "$PATH"; }} > tmp; mv tmp {i}\n')
            term.wait(lambda _: dest.exists())
            rows = dest.read_text().splitlines()
            with self.subTest(step=i):
                self.assertEqual(rows[:-2], [str(root / name) for name in ("devenv", "sqlite3", "fzf", "jj")]
                                 + ["--reverse", "personal", "--no-sort", str(root / "jj")])
                self.assertEqual(rows[-2], rows[-1])
                paths = rows[-1].split(":")
                self.assertEqual(len(paths), len(set(paths)))
