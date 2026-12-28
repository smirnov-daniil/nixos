import os
import pathlib
import tempfile
import unittest
import unittest.mock

from test_history import Terminal


class Completions(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="tab test ")
        self.addCleanup(temp.cleanup)
        self.cwd = pathlib.Path(temp.name)
        self.env = dict(COMMANDS=os.environ["COMMANDS"], PATH=os.environ["PATH"], HOME=temp.name, TERM="xterm-256color", LANG="C.UTF-8")

    def start(self, executable=None):
        executable = executable or os.environ["ZSH_TEST_WRAPPER"]
        with unittest.mock.patch.dict(os.environ, ZSH_TEST_WRAPPER=executable):
            self.term = Terminal(self)
        self.term.send("capture() { print -r -- \"$BUFFER\" > $HOME/candidate; BUFFER=''; }; zle -N capture; bindkey '^Xb' capture\n")

    def tab(self, prefix, expected):
        path = self.cwd / "candidate"
        path.unlink(missing_ok=True)
        self.term.send(prefix + "\t\x18b")
        self.term.wait(lambda _: path.exists() and path.stat().st_size)
        self.assertEqual(path.read_text().strip(), expected)

    def bindings(self):
        state = self.cwd / "bindings"
        self.term.send('for c in $(<$COMMANDS) codex claude; do print -r -- "$c ${_comps[$c]:-missing}"; done > bindings.tmp; mv bindings.tmp bindings\n')
        self.term.wait(lambda _: state.exists())
        bindings = dict(line.split() for line in state.read_text().splitlines())
        self.assertNotIn("missing", bindings.values())
        self.assertEqual(bindings["codex"], "_codex")
        self.assertEqual(bindings["claude"], "_claude")
        return bindings

    def test_external(self):
        for name, body in {
            "codex": """test "$*" = "completion zsh" || exit 1
cat <<'ZSH'
#compdef codex
_codex() { print x >> "$HOME/tabs"; compadd -- generated; }
if [ "$funcstack[1]" = "_codex" ]; then _codex "$@"; else compdef _codex codex; fi
ZSH""",
            "claude": """case "$*" in
  --help) printf 'Commands:\\n  project|proj  Manage projects\\n' ;;
  'proj --help') printf 'Options:\\n  -l, --local  Local\\n' ;;
  *) exit 1 ;;
esac""",
        }.items():
            path = self.cwd / name
            path.write_text("#!" + os.environ["BASH"] + '\necho "$0" >> "$HOME/calls"\n' + body + "\n")
            path.chmod(0o755)
        self.env["PATH"] = str(self.cwd) + os.pathsep + self.env["PATH"]
        self.start()
        self.assertFalse((self.cwd / "calls").exists())
        self.tab("codex gene", "codex generated")
        self.tab("claude proj --loc", "claude proj --local")
        project = self.cwd / "project"
        project.mkdir()
        other = project / "codex"
        other.write_text((self.cwd / "codex").read_text().replace("generated", "alternate"))
        other.chmod(0o755)
        self.term.send('saved=$PATH; path=($PWD/project $path)\n')
        self.tab("codex alt", "codex alternate")
        self.term.send('PATH=$saved\n')
        self.tab("codex gene", "codex generated")
        self.assertEqual((self.cwd / "tabs").read_text().splitlines(), ["x"] * 3)

    def test_standalone(self):
        self.start(os.environ["STANDALONE"])
        self.tab("pi inst", "pi install")

    def test_project(self):
        self.start()
        self.tab("pi inst", "pi install")
        self.term.send('saved=$PATH; personal() { compadd -- local-choice; }; compdef personal my-command; compdef mygit=git mypi=pi\n')
        for variant in ["first", "second"]:
            root = self.cwd / variant
            (root / "bin").mkdir(parents=True)
            command = root / "bin" / "sample"
            command.touch(mode=0o755)
            directory = root / "share/zsh" / ("vendor-completions" if variant == "first" else "site-functions")
            directory.mkdir(parents=True)
            (root / "bin/pi").touch(mode=0o755)
            (directory / "_jj").symlink_to(os.environ["NATIVE_JJ"])
            (directory / "_pi").write_text(f"#compdef pi\ncompadd -- custom-{variant}\n")
            (directory / "_transient").write_text("#compdef transient\ncompdef _files transient\ncompadd -- temporary\n")
            (directory / "_sample").write_text(
                f"#compdef sample\n_sample_impl() {{ compadd -- result-{variant}; }}\n"
                "compdef _sample_impl sample\n_sample_impl\n"
            )
        for variant in ["first", "second", "first"]:
            self.term.send(f'PATH="$PWD/{variant}/bin:$saved"\n')
            self.tab("sample result-", f"sample result-{variant}")
            self.tab("jj stat", "jj status")
            self.tab("pi cust", f"pi custom-{variant}")
        self.term.send('PATH="$saved:$PWD/first/bin"\n')
        self.tab("pi inst", "pi install")
        self.tab("transient temp", "transient temporary")
        self.term.send('PATH=$saved\nprint -r -- "$+_comps[sample] $+functions[_sample] $+functions[_sample_impl] $+_comps[transient] $_services[mygit]" > state\n')
        state = self.cwd / "state"
        self.term.wait(lambda _: state.exists() and state.stat().st_size)
        self.assertEqual(state.read_text().strip(), "0 0 0 0 git")
        self.tab("my-command local-c", "my-command local-choice")
        self.tab("mypi inst", "mypi install")
        self.tab("pi inst", "pi install")

        self.term.send('cd first; path=($path[1] bin $path)\n')
        self.tab("pi cust", "pi custom-first")
        self.term.send("cd ../second\n")
        self.tab("pi cust", "pi custom-second")
        self.term.send('compdef personal pi\nPATH=$saved\nPATH="$PWD/bin:$saved"\nPATH=$saved\n')
        self.tab("pi local-c", "pi local-choice")

    def test_commands(self):
        self.start()
        bindings = self.bindings()
        actual = {
            path.name for directory in os.environ["TOOL_PATH"].split(os.pathsep)
            for path in pathlib.Path(directory).glob("*")
            if not path.name.startswith(".") and path.is_file() and os.access(path, os.X_OK)
        }
        self.assertEqual(set(bindings), actual | {"codex", "claude"})
        covered = {"codex", "claude"}
        (self.cwd / "unique-file").touch()
        (self.cwd / "example.zip").touch()
        (self.cwd / "project-test").mkdir()
        for names, prefix, suffix in [
            ("7z 7za 7zr", "l -sl", "t"),
            ("animate display identify import montage", "-hel", "p"),
            ("composite convert mogrify", "-qual", "ity"),
            ("batgrep", "--ignore-c", "ase"),
            ("batwatch", "--wat", "cher"),
            ("batman htop jq manix sshfs wget zip", "--hel", "p"),
            ("battail wl-copy wl-paste killall git-cvsserver", "--vers", "ion"),
            ("ffmpeg sqlite3", "-vers", "ion"),
            ("git-receive-pack git-upload-pack", "--stateless-r", "pc"),
            ("git-shell", "-c git-upload-p", "ack"),
            ("git-upload-archive", "project-t", "est/"),
            ("openssl", "s_clie", "nt"),
            ("unzip zipinfo", "example.z", "ip"),
            ("n", "--hel", "p"),
            ("devenv", "she", "ll"),
            ("secretspec", "compl", "etions"),
            ("openspec", "vers", "ion"),
            ("jjui", "-vers", "ion"),
            ("kak", "-vers", "ion"),
            ("statix", "expl", "ain"),
            ("reviewctl", "comm", "ents"),
            ("cliphist", "delete-q", "uery"),
            ("rex-tui", "cre", "ate"),
            ("tuicr", "rev", "iew"),
            ("oh-my-posh", "deb", "ug"),
            ("git", "stat", "us"),
            ("git", "co --det", "ach"),
            ("jj", "l --tem", "plate"),
            ("jj", "stat", "us"),
            ("nh", "os swi", "tch"),
            ("pi", "--vers", "ion"),
            ("rex", "--hel", "p"),
            ("hx bw rg bat fd eza exa fzf glab glow mcat tree-sitter zoxide alejandra x f btop impala nil nixd nix-inspect serie wiremix batfd", "--vers", "ion"),
        ]:
            for name in names.split():
                with self.subTest(name=name):
                    if name not in ("x", "n", "f"):
                        self.assertNotEqual(bindings[name], "_files")
                        covered.add(name)
                    self.tab(name + " " + prefix, name + " " + prefix + suffix)
        fallback = set("""
            apt-fzf-search asdf-fzf-install asdf-fzf-remove asdf-fzf-uninstall brightnessctl c_rehash
            chrome-bookmark-browser chrome-history cliphist-fuzzel-img cliphist-fzf cliphist-fzf-sixel
            cliphist-rofi cliphist-rofi-img cliphist-wofi-img compare conjure d-attach d-image-rm d-rm
            d-stop-container devenv-proxy devenv-run-tests ffplay ffprobe fif file funzip
            fzf-brew-cask-install fzf-brew-cask-uninstall fzf-brew-install fzf-brew-uninstall
            fzf-brew-update fzf-browse-pods fzf-find-edit fzf-git-branch fzf-git-checkout fzf-grep-edit
            fzf-kill fzf-share fzf-tmux fzf-vscode genactions git-credential-netrc git-http-backend
            git-jump imv imv-dir imv-msg imv-wayland imv-x11 lessfilter-fzf magick magick-script
            microfetch mount.fuse.sshfs mount.sshfs nix-check-bin pr-list qt-faststart reviewctl-setup
            rex-open scalar stream tm tmux-kill tmux-search unzipsfx vagrant-box-search wtype zipcloak
            zipgrep zipnote zipsplit
        """.split())
        self.assertEqual(actual - covered, fallback)
        for name in sorted(fallback):
            with self.subTest(name=name):
                self.assertEqual(bindings[name], "_files")
                self.tab(name + " unique-f", name + " unique-file")
