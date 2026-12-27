import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path


class Precedence(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.home = self.root / "home"
        self.xdg = self.root / "xdg"
        self.home.mkdir()
        self.xdg.mkdir()
        self.env = {
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.xdg),
            "PATH": os.environ["PATH"],
            "LANG": "C.UTF-8",
            "TERM": "dumb",
        }

    def invoke(self, tool, *args, cwd=None, **env):
        return subprocess.run(
            [os.environ[tool], *args], cwd=cwd or self.root, env=self.env | env,
            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=20,
        )

    def call(self, tool, *args, **kwargs):
        result = self.invoke(tool, *args, **kwargs)
        self.assertEqual(result.returncode, 0, f"{tool} {args}: {result.stderr}")
        return result.stdout.strip()

    def test_git_personal(self):
        (self.home / ".gitconfig").write_text("[alias]\nst = personal\n")
        args = ["config", "--get", "alias.st"]
        self.assertEqual(self.call("nativeGit", *args), "personal")
        self.assertEqual(self.call("git", *args), "personal")

    def test_jj_personal(self):
        (self.xdg / "jj").mkdir()
        (self.xdg / "jj/config.toml").write_text('snapshot.max-new-file-size = "8MiB"\n')
        args = ["config", "get", "snapshot.max-new-file-size"]
        self.assertEqual(self.call("nativeJj", *args), "8MiB")
        self.assertEqual(self.call("jj", *args), "8MiB")

    def test_git_write(self):
        self.call("git", "config", "--global", "user.name", "Alice")
        self.assertEqual(self.call("nativeGit", "config", "user.name"), "Alice")

    def test_jj_write(self):
        self.call("jj", "config", "set", "--user", "user.name", "Alice")
        self.assertEqual(self.call("nativeJj", "config", "get", "user.name"), "Alice")

    def test_defaults_without_startup_writes(self):
        for tool, args in [
            ("git", ["config", "user.name"]),
            ("jj", ["config", "get", "user.name"]),
        ]:
            self.assertEqual(self.call(tool, *args), os.environ["defaultName"])
        self.assertEqual(self.call("git", "config", "alias.st"), "status --short --branch")
        self.assertEqual(self.call("jj", "config", "get", "snapshot.max-new-file-size"), "15MiB")
        self.assertEqual(self.invoke("git", "config", "user.email").returncode, 1)
        self.assertFalse(self.call("jj", "config", "list", "user.email"))
        for path in self.home, self.xdg:
            self.assertEqual(list(path.iterdir()), [])

    def test_native_git_child(self):
        personal = self.home / ".gitconfig"
        personal.write_text(f'[alias]\nchild = "!{os.environ["nativeGit"]} var GIT_CONFIG_SYSTEM"\n')
        self.assertEqual(self.call("git", "child"), self.call("nativeGit", "var", "GIT_CONFIG_SYSTEM"))
        personal.write_text(f'[alias]\nchild = "!{os.environ["nativeGit"]} config --get alias.st"\n')
        self.assertEqual(self.invoke("git", "child").returncode, 1)
        self.assertEqual(self.call("git", "config", "alias.st"), "status --short --branch")

    def test_git_system(self):
        system = self.call("nativeGit", "var", "GIT_CONFIG_SYSTEM")
        self.assertEqual(self.call("git", "config", "--system", "include.path"), system)
        defaults = Path(self.call("git", "var", "GIT_CONFIG_SYSTEM"))
        self.assertTrue(defaults.is_relative_to("/nix/store"))
        synthetic = self.root / "system"
        synthetic.write_text("[user]\nname = System\n")
        combined = self.root / "combined"
        combined.write_text(defaults.read_text().replace(system, str(synthetic)))
        names = self.call("git", "config", "--get-all", "user.name", GIT_CONFIG_SYSTEM=str(combined))
        self.assertEqual(names.splitlines(), [os.environ["defaultName"], "System"])
        self.assertEqual(self.invoke("git", "config", "alias.st", GIT_CONFIG_NOSYSTEM="1").returncode, 1)
        alternate = self.root / "system config"
        alternate.write_text("[user]\nname = System\n")
        self.assertEqual(self.call("git", "var", "GIT_CONFIG_SYSTEM", GIT_CONFIG_SYSTEM=str(alternate)), str(alternate))
        self.assertEqual(self.call("git", "config", "user.name", GIT_CONFIG_SYSTEM=str(alternate)), "System")
        project = self.root / "global"
        project.write_text("[user]\nname = Caller\n")
        (self.home / ".gitconfig").write_text("[user]\nname = Hidden\n")
        self.assertEqual(self.call("git", "config", "user.name", GIT_CONFIG_GLOBAL=str(project)), "Caller")
        self.assertEqual(self.call("git", "config", "user.name", GIT_CONFIG_GLOBAL=""), os.environ["defaultName"])

    def test_git_worktrees(self):
        xdg = self.xdg / "git/config"
        xdg.parent.mkdir()
        xdg.write_text("[user]\nname = XDG\nemail = user@example.test\n")
        self.assertEqual(self.call("git", "config", "user.name"), "XDG")
        personal = self.home / ".gitconfig"
        include = self.home / "extra"
        include.write_text("[user]\nname = Include\n")
        personal.write_text("[user]\nname = Home\n[include]\npath = extra\n")
        self.assertEqual(self.call("git", "config", "user.name"), "Include")
        main, second = self.root / "main", self.root / "second"
        self.call("git", "init", main)
        self.call("git", "config", "--local", "user.name", "Repo", cwd=main)
        self.call("git", "config", "extensions.worktreeConfig", "true", cwd=main)
        self.call("git", "commit", "--allow-empty", "-m", "fixture", cwd=main)
        self.call("git", "worktree", "add", "--detach", second, cwd=main)
        for cwd, name in [(main, "One"), (second, "Two")]:
            self.assertEqual(self.call("git", "config", "user.name", cwd=cwd), "Repo")
            self.call("git", "config", "--worktree", "user.name", name, cwd=cwd)
        for cwd, name in [(main, "One"), (second, "Two")]:
            output = self.call("git", "config", "--show-origin", "--show-scope", "--get-all", "user.name", cwd=cwd)
            scopes, files, names = zip(*(line.split("\t") for line in output.splitlines()))
            self.assertEqual(scopes, ("system", "global", "global", "global", "local", "worktree"))
            self.assertEqual(files[1:4], tuple("file:" + str(p) for p in (xdg, personal, include)))
            self.assertEqual(names, (os.environ["defaultName"], "XDG", "Home", "Include", "Repo", name))
            self.assertEqual(self.call("git", "config", "alias.ci", cwd=cwd), "commit")
            self.assertTrue(self.call("git", "var", "GIT_AUTHOR_IDENT", cwd=cwd).startswith(f"{name} <user@example.test>"))
            self.assertTrue(self.call("git", "var", "GIT_COMMITTER_IDENT", cwd=cwd).startswith(f"{name} <user@example.test>"))
        self.assertEqual(self.call("git", "config", "user.name"), "Include")

    def test_native_write_destinations(self):
        def written(tool, args, files, override):
            with tempfile.TemporaryDirectory(dir=self.root) as root:
                root = Path(root)
                for name in files:
                    path = root / name
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text("")
                env = {"HOME": str(root), "XDG_CONFIG_HOME": str(root / "xdg")}
                if override:
                    env[override] = str(root / "custom config")
                self.call(tool, "config", *args, "user.name", "Writer", **env)
                return {p.relative_to(root): p.read_text() for p in root.rglob("*") if p.is_file()}

        for tool, native, args, paths, override in [
            ("git", "nativeGit", ["--global"], [".gitconfig", "xdg/git/config"], "GIT_CONFIG_GLOBAL"),
            ("jj", "nativeJj", ["set", "--user"], [".jjconfig.toml", "xdg/jj/config.toml", "xdg/jj/conf.d/10.toml"], "JJ_CONFIG"),
        ]:
            for files in [[], *[[path] for path in paths], paths]:
                for key in [None, override]:
                    with self.subTest(tool=tool, files=files, override=key):
                        expected = written(native, args, files, key)
                        self.assertTrue(any("Writer" in data for data in expected.values()))
                        self.assertEqual(written(tool, args, files, key), expected)

    def test_jj_config_paths(self):
        (self.home / ".jjconfig.toml").write_text('user.name = "Hidden"\n')
        custom = self.root / "custom file"
        custom.write_text('user.name = "Explicit"\n')
        directory = self.root / "conf"
        directory.mkdir()
        (directory / "name.toml").write_text('user.name = "Directory"\n')
        for paths in ("", str(custom), f"{custom}:{directory}", f"{directory}:{custom}"):
            with self.subTest(paths=paths):
                args = ["config", "list", "--include-overridden", "user.name"]
                expected = self.call("nativeJj", *args, JJ_CONFIG=paths)
                self.assertEqual(self.call("jj", *args, JJ_CONFIG=paths), expected)

    def test_jj_workspaces(self):
        legacy = self.home / ".jjconfig.toml"
        primary = self.xdg / "jj/config.toml"
        first = self.xdg / "jj/conf.d/10-first.toml"
        last = self.xdg / "jj/conf.d/20-last.toml"
        legacy.write_text('user.name = "Legacy"\nuser.email = "user@example.test"\n')
        self.assertEqual(self.call("jj", "config", "get", "user.name"), "Legacy")
        first.parent.mkdir(parents=True)
        primary.write_text('user.name = "Primary"\n')
        last.write_text('user.name = "Last"\n')
        first.write_text('user.name = "First"\n')
        self.assertEqual(self.call("jj", "config", "get", "user.name"), "Last")
        main, second = self.root / "main", self.root / "second"
        self.call("jj", "git", "init", main)
        self.call("jj", "config", "set", "--repo", "user.name", "Repo", cwd=main)
        self.call("jj", "workspace", "add", second, cwd=main)
        for cwd, name in [(main, "One"), (second, "Two")]:
            self.assertEqual(self.call("jj", "config", "get", "user.name", cwd=cwd), "Repo")
            self.call("jj", "config", "set", "--workspace", "user.name", name, cwd=cwd)
        for cwd, name in [(main, "One"), (second, "Two")]:
            output = self.call("jj", "config", "list", "--include-overridden", "-T",
                               r'json(self) ++ "\n"', "user.name", cwd=cwd)
            layers = [json.loads(line) for line in output.splitlines()]
            self.assertEqual([x["source"] for x in layers], ["system"] + 4 * ["user"] + ["repo", "workspace"])
            self.assertEqual([Path(x["path"]) for x in layers[1:5]], [legacy, primary, first, last])
            self.assertEqual([x["value"] for x in layers],
                             [os.environ["defaultName"], "Legacy", "Primary", "First", "Last", "Repo", name])
            self.assertEqual([x["is_overridden"] for x in layers], [True] * 6 + [False])
            self.assertEqual(self.call("jj", "config", "get", "snapshot.max-new-file-size", cwd=cwd), "15MiB")
            self.call("jj", "new", cwd=cwd)
            self.assertEqual(self.call("jj", "log", "-r", "@", "--no-graph", "-T", "author.name()", cwd=cwd), name)
        self.assertEqual(self.call("jj", "config", "get", "user.name"), "Last")

    def test_jjui_uses_wrapped_jj(self):
        editor = os.environ["uiProbe"]
        result = self.call("jjui", "--config", EDITOR=editor, PATH="/no-external-jj")
        self.assertEqual(result.splitlines(), ["15MiB", os.environ["defaultName"]])
        script = 'EDITOR="$1" jjui --config'
        result = self.call("customBundle", "-c", script, "test", editor)
        self.assertEqual(result.splitlines(), ["15MiB", os.environ["customName"]])
        (self.home / ".jjconfig.toml").write_text('user.name = "Personal"\n')
        result = self.call("customBundle", "-c", script, "test", editor)
        self.assertEqual(result.splitlines(), ["15MiB", "Personal"])

    def test_project_binaries_do_not_inherit_wrapper_settings(self):
        project = self.root / "project"
        tools = project / "bin"
        tools.mkdir(parents=True)
        for name, tool in [("git", "nativeGit"), ("jj", "nativeJj")]:
            (tools / name).symlink_to(os.environ[tool])
        script = """
            set -eu
            probe() {
                command -v git
                command -v jj
                git config --show-scope --get user.name
                jj config list -T 'source ++ ":" ++ value ++ "\\n"' user.name
            }
            probe
            old=$PATH
            test -z "${GIT_CONFIG_GLOBAL-}${JJ_CONFIG-}${GIT_CONFIG_SYSTEM-}${JJ_CONFIG_SYSTEM_DEFAULTS-}"
            cd project
            PATH=$PWD/bin:$PATH
            command -v git
            command -v jj
            code=0
            git config --get user.name || code=$?
            test "$code" -eq 1
            names=$(jj config list user.name)
            test -z "$names"
            "$1" config --show-scope --get user.name
            "$2" config list -T 'source ++ ":" ++ value ++ "\\n"' user.name
            PATH=$old
            cd ..
            probe
        """
        git, jj = os.environ["git"], os.environ["jj"]
        output = self.call("bundle", "-c", script, "test", git, jj)
        name = os.environ["defaultName"]
        defaults = [f"system\t{name}", f'system:"{name}"']
        outside = [git, jj, *defaults]
        inside = [str(tools / "git"), str(tools / "jj"), *defaults]
        self.assertEqual(output.splitlines(), outside + inside + outside)

    def test_bundle(self):
        script = "git config user.name && jj config get user.name"
        for shell, name in [("bundle", os.environ["defaultName"]), ("customBundle", os.environ["customName"])]:
            self.assertEqual(self.call(shell, "-c", script).splitlines(), [name, name])
        (self.home / ".gitconfig").write_text("[user]\nname = Personal\n")
        (self.home / ".jjconfig.toml").write_text('user.name = "Personal"\n')
        self.assertEqual(self.call("customBundle", "-c", script).splitlines(), ["Personal", "Personal"])
        env = {
            "GIT_AUTHOR_NAME": "Author", "GIT_COMMITTER_NAME": "Committer",
            "GIT_AUTHOR_EMAIL": "one@example.test", "GIT_COMMITTER_EMAIL": "two@example.test",
            "JJ_USER": "Caller", "JJ_EMAIL": "three@example.test",
        }
        script = """
            git var GIT_AUTHOR_IDENT && git var GIT_COMMITTER_IDENT &&
            jj config get user.name && jj config get user.email &&
            test -z "$GIT_CONFIG_SYSTEM$JJ_CONFIG_SYSTEM_DEFAULTS$JJUI_CONFIG_DIR"
        """
        author, committer, user, email = self.call("customBundle", "-c", script, **env).splitlines()
        self.assertTrue(author.startswith("Author <one@example.test>"))
        self.assertTrue(committer.startswith("Committer <two@example.test>"))
        self.assertEqual((user, email), ("Caller", "three@example.test"))


if __name__ == "__main__":
    unittest.main()
