"""Regression tests for source discovery, pins, and explicit deployment commands."""

import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
HELPERS = ROOT / "tools/sources.nix"
COMMAND = ROOT / "tools/flake-dev.sh"


class SourceFixture(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="flake-sources-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)

    def create(self, name, content="{}"):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        return path

    def evaluate(self, operation):
        expression = f"(import {HELPERS}).{operation} (builtins.toPath {json.dumps(str(self.root))})"
        result = subprocess.run(
            ["nix", "eval", "--impure", "--json", "--expr", expression],
            check=True, text=True, capture_output=True,
        )
        return json.loads(result.stdout)

    def relative_files(self, operation):
        return [str(Path(path).relative_to(self.root)) for path in self.evaluate(operation)]

    def test_only_module_roots_are_discovered(self):
        modules = ["tests/test.nix", "modules/sample.nix", "nixos/features/new.nix", "packages/new.nix"]
        data = ["hosts/tai-lung/default.nix", "hosts/aku/default.nix", "hosts/gru/default.nix", "hosts/lich/default.nix", "hosts/new/default.nix", "hosts/slade/default.nix", "profiles/example.nix"]
        others = ["parts.nix", "theme.nix", "extra.nix", "tools/test.nix", "checks/old.nix", "docs/examples/example.nix",
                  "user/local.nix", "hosts/_helper.nix", "packages/new/flake.nix", "nixos/devenv.nix",
                  "openwrt/features/new.nix", "openwrt/hosts/slade/default.nix", "hosts/new/other.nix"]
        for name in modules + others + data:
            self.create(name)
        self.assertEqual(self.relative_files("moduleFiles"), modules)
        self.assertCountEqual(self.relative_files("dataFiles"), data)
        self.assertCountEqual(self.relative_files("nixFiles"), modules + others + data)

    def test_default_is_a_module_boundary_only_for_discovery(self):
        modules = ["packages/app/default.nix", "packages/other/main.nix"]
        helpers = ["packages/app/settings.nix", "packages/app/sub/default.nix", "packages/other/_private.nix"]
        for name in modules + helpers:
            self.create(name)
        (self.root / "packages/other/default.nix").symlink_to("main.nix")
        self.assertEqual(self.relative_files("moduleFiles"), modules)
        self.assertCountEqual(self.relative_files("nixFiles"), modules + helpers)

    def test_generated_hidden_and_symlinked_modules_are_not_imported(self):
        for name in ["packages/.devenv/bootstrap/default.nix", "packages/.direnv/a.nix", "hosts/.hidden/a.nix",
                     "packages/node_modules/vendor/module.nix", "hosts/result-test/a.nix", "hosts/devenv.local.nix"]:
            self.create(name, "not valid Nix")
        (self.root / "hosts/cycle").symlink_to(self.root, target_is_directory=True)
        (self.root / "packages/linked.nix").symlink_to(self.root / "hosts/devenv.local.nix")
        (self.root / "tests").symlink_to(self.create("docs/example.nix").parent, target_is_directory=True)
        (self.root / "profiles").symlink_to(self.root / "docs", target_is_directory=True)
        (self.root / "hosts/tai-lung").symlink_to(self.root / "docs", target_is_directory=True)
        self.assertEqual(self.relative_files("dataFiles"), [])
        self.assertEqual(self.relative_files("moduleFiles"), [])
        self.assertEqual(self.relative_files("nixFiles"), ["docs/example.nix"])

    def test_host_profiles_follow_new_regular_entrypoints(self):
        self.assertEqual(self.evaluate("hostNames"), [])
        for name in ["hosts/new/default.nix", "hosts/server-5/default.nix", "hosts/.tmp/default.nix", "hosts/bad.name/default.nix",
                     "hosts/partial/configuration.nix", "hosts/result-test/default.nix"]:
            self.create(name)
        (self.root / "hosts/link").symlink_to(self.root / "hosts/new", target_is_directory=True)
        (self.root / "hosts/partial/default.nix").symlink_to(self.root / "hosts/new/default.nix")
        self.assertEqual(self.evaluate("hostNames"), ["new", "server-5"])
        self.assertEqual(self.relative_files("dataFiles"), ["hosts/new/default.nix", "hosts/server-5/default.nix"])

    def test_formatter_includes_helpers_and_devenv(self):
        for name in ["_helper.nix", "devenv.nix", "flake.nix", ".devenv/generated.nix"]:
            self.create(name)
        self.assertEqual(self.relative_files("nixFiles"), ["_helper.nix", "devenv.nix", "flake.nix"])

    def test_host_secrets_cannot_supply_code(self):
        layout = ROOT / "tests/_layout-check.nix"
        expr = f"import {layout} (builtins.toPath {json.dumps(str(self.root))})"
        command = ["nix", "eval", "--offline", "--impure", "--expr", expr]
        for host in ("tai-lung", "new"):
            self.create(f"hosts/{host}/default.nix")
            self.create(f"hosts/{host}/hardware.nix")
        self.create("hosts/tai-lung/secrets/secrets.yaml")
        self.create("hosts/new/secrets/router.enc.yaml")
        subprocess.run(command, check=True, capture_output=True)
        for host, name in [("tai-lung", "helper.nix"), ("new", "start.sh"), ("new", "result-code.nix"),
                           ("tai-lung", "result-run.sh"), ("new", ".hidden.nix")]:
            with self.subTest(host=host, name=name):
                path = self.create(f"hosts/{host}/secrets/{name}", "not executable")
                self.assertEqual(self.relative_files("moduleFiles"), [])
                self.assertCountEqual(self.relative_files("nixFiles"), [f"hosts/{h}/{f}.nix" for h in ("new", "tai-lung") for f in ("default", "hardware")])
                result = subprocess.run(command, text=True, capture_output=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(str(path.relative_to(self.root)), result.stderr)
                path.unlink()

    def test_snapshot_includes_new_files_and_encrypted_secret_policies(self):
        self.create("hosts/new/configuration.nix")
        self.create("hosts/new/secrets/.sops.yaml", "encrypted fixture policy")
        snapshot = Path(self.evaluate("snapshot"))
        self.assertTrue((snapshot / "hosts/new/configuration.nix").is_file())
        self.assertTrue((snapshot / "hosts/new/secrets/.sops.yaml").is_file())

    def test_runtime_changes_do_not_change_snapshot(self):
        self.create("parts.nix")
        before = self.evaluate("snapshot")
        for name in [".devenv/state.db", ".jj/state", ".git/config", ".direnv/cache",
                     ".env", ".env.local", "devenv.local.nix", "devenv.local.yaml", "result/a"]:
            self.create(name, "local data")
        with socket.socket(socket.AF_UNIX) as runtime_socket:
            runtime_socket.bind(str(self.root / ".devenv/runtime.sock"))
            self.assertEqual(self.evaluate("snapshot"), before)
        self.create("parts.nix", "{ changed = true; }")
        self.assertNotEqual(self.evaluate("snapshot"), before)

    def test_snapshot_uses_project_hidden_paths_only(self):
        for name in [".gitignore", ".github/workflows/check.yml", "hosts/test/secrets/.sops.yaml"]:
            self.create(name)
        self.create("packages/demo/source.nix")
        before = self.evaluate("snapshot")
        for name in [".codex/mock.txt", ".scratch/mock.txt", ".ruff_cache/data", ".aws/fixture",
                     "packages/demo/.cache/mock", "packages/demo/.mock", ".github/.state/demo"]:
            self.create(name)
        self.assertEqual(self.evaluate("snapshot"), before)
        self.assertTrue((Path(before) / ".github/workflows/check.yml").is_file())
        self.assertTrue((Path(before) / "hosts/test/secrets/.sops.yaml").is_file())

    def test_agent_resources_remain_but_local_state_is_excluded(self):
        resources = [".pi/skills/demo/SKILL.md", ".agents/rules/project.md", ".claude/skills/demo/SKILL.md"]
        for name in resources:
            self.create(name)
        before = self.evaluate("snapshot")
        for name in [".pi/state/session.json", ".pi/memory/MEMORY.md", ".pi/settings.json", ".claude/cache/session.json",
                     ".agents/memory/MEMORY.md", ".tasks/project/STATE.md", "node_modules/demo/index.js"]:
            self.create(name, "local data")
        self.assertEqual(self.evaluate("snapshot"), before)
        for name in resources:
            self.assertTrue((Path(before) / name).is_file())

    def test_claude_generated_files_are_excluded_but_handwritten_commands_remain(self):
        self.create(".claude/commands/review.md", "handwritten instructions")
        before = self.evaluate("snapshot")
        for name in [".claude/settings.json", ".claude/settings.local.json",
                     ".claude/commands/flake-check.md", ".claude/commands/flake-format.md"]:
            self.create(name, "generated settings or local permissions")
        self.assertEqual(self.evaluate("snapshot"), before)
        self.assertTrue((Path(before) / ".claude/commands/review.md").is_file())


class PinTests(unittest.TestCase):
    def test_shell_and_flake_use_the_same_nixpkgs(self):
        def locked_input(filename, name):
            lock = json.loads((ROOT / filename).read_text())
            node = lock["nodes"][lock["root"]]["inputs"][name]
            return lock["nodes"][node]["locked"]

        flake = locked_input("flake.lock", "nixpkgs")
        shell = locked_input("devenv.lock", "nixpkgs")
        self.assertEqual(flake, shell, "Run python3 tools/sync_nixpkgs.py")
        self.assertIn(f"github:NixOS/nixpkgs/{flake['rev']}", (ROOT / "devenv.yaml").read_text())


class PinSyncTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / "tools").mkdir()
        self.command = ["python3", "tools/sync_nixpkgs.py"]
        for name in ["flake.lock", "devenv.yaml", "devenv.lock", "tools/sync_nixpkgs.py"]:
            (self.root / name).write_bytes((ROOT / name).read_bytes())
        lock = json.loads((self.root / "devenv.lock").read_text())
        node = lock["nodes"][lock["root"]]["inputs"]["nixpkgs"]
        rev = lock["nodes"][node]["locked"]["rev"]
        for path in [self.root / "devenv.yaml", self.root / "devenv.lock"]:
            path.write_text(path.read_text().replace(rev, "0" * 40))

    def test_sync_updates_only_the_shell_pin(self):
        for _ in range(2):
            subprocess.run(self.command, cwd=self.root, check=True)
            for name in ["flake.lock", "devenv.yaml", "devenv.lock"]:
                self.assertEqual((self.root / name).read_bytes(), (ROOT / name).read_bytes())

    def test_sync_refuses_an_unrecognized_shell_url_before_writing(self):
        before = (self.root / "devenv.lock").read_bytes()
        (self.root / "devenv.yaml").write_text("inputs: {}\n")
        result = subprocess.run(self.command, cwd=self.root, text=True, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("inputs.nixpkgs.url", result.stderr)
        self.assertEqual((self.root / "devenv.lock").read_bytes(), before)


class CommandTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="flake-commands-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        for name in ("gru", "tai-lung", "server-5", "edge", "rd05", "slade"):
            directory = self.root / "hosts" / name
            directory.mkdir(parents=True)
            (directory / "default.nix").write_text("{}")
        mock = self.root / "nix"
        mock.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, sys\n"
            "with open(os.environ['NIX_TEST_LOG'], 'a') as log:\n"
            "    log.write(json.dumps(sys.argv[1:]) + '\\n')\n"
            "if sys.argv[1] == 'eval':\n"
            "    if any(arg.endswith('#openwrtConfigurations') for arg in sys.argv):\n"
            "        print(json.dumps(['edge', 'rd05', 'slade']))\n"
            "        sys.exit(0)\n"
            "    if any('#deploy.nodes.' in arg for arg in sys.argv):\n"
            "        print(json.dumps({'hostname': 'fixture.invalid', 'sshUser': 'deploy', 'interactiveSudo': bool(os.getenv('TEST_SUDO')), 'sshOpts': ['-p', '2202', '-i', '~/.ssh/tai-lung-deploy', '-o', 'StrictHostKeyChecking=yes'], 'activation': '/nix/store/fixture.drv'}))\n"
            "        sys.exit(int(os.environ.get('NIX_TEST_DEPLOY_EVAL_EXIT', '0')))\n"
            "    if any('#nixosConfigurations.tai-lung.config' in arg for arg in sys.argv):\n"
            "        mesh = None if os.getenv('NO_MESH') else {'endpoint': os.getenv('MESH_ENDPOINT', 'fixture.invalid'), 'directIPv4Probe': os.getenv('MESH_PROBE', 'tailscale-ping') or None}\n"
            "        print(json.dumps({'mesh': mesh, 'auto': not os.getenv('LAN_ONLY'), 'lan': not os.getenv('MESH_ONLY'), 'user': 'admin', 'port': 2202, 'domain': 'example.org', 'publicPort': None if os.getenv('NO_PUBLIC_SSH') else 9443}))\n"
            "        sys.exit(0)\n"
            "    if sys.argv[-1] == 'builtins.currentSystem': print('x86_64-linux')\n"
            "    elif sys.argv[-1] == 'builtins.attrNames': print(json.dumps(['pi-runtime', 'sanctum-invariants']))\n"
            "    elif os.getenv('FLAKE_DEV_ROOT') == os.getenv('FLAKE_SKINEM_SOURCE'): print('/nix/store/fixture-override')\n"
            "    else: print('/nix/store/fixture-source')\n"
            "if sys.argv[1] == 'build' and 'NIX_TEST_BUILD_EXIT' in os.environ: sys.exit(int(os.environ['NIX_TEST_BUILD_EXIT']))\n"
            "if sys.argv[1] == 'run': sys.exit(int(os.environ.get('NIX_TEST_RUN_EXIT', '0')))\n"
            "sys.exit(int(os.environ.get('NIX_TEST_EXIT', '0')))\n"
        )
        mock.chmod(0o755)
        ping = self.root / "tailscale"
        ping.write_text('#!/usr/bin/env bash\necho "$*" >> "$DEVENV_ROOT/pings"\necho "pong from fixture (100.64.0.1) via ${TEST_ENDPOINT:-DERP(hel)} in 1ms"\n')
        ping.chmod(0o755)
        ip = self.root / "ip"
        ip.write_text("""#!/usr/bin/env bash
if [[ $* == *route* ]]; then
  echo '[{"dev":"eth0"}]'
else
  echo '[{"link_type":"ether","flags":["UP"],"addr_info":[{"family":"inet","local":"192.168.10.2","prefixlen":24}]}]'
fi
""")
        ip.chmod(0o755)
        cpu_count = self.root / "nproc"
        cpu_count.write_text('#!/usr/bin/env bash\nprintf "%s\\n" "${NIX_TEST_CPU_COUNT:-8}"\n')
        cpu_count.chmod(0o755)
        self.log = self.root / "calls.jsonl"
        self.env = dict(os.environ, DEVENV_ROOT=str(self.root), FLAKE_HOST="",
                        CI="", GITHUB_ACTIONS="",
                        FLAKE_SKINEM_SOURCE="", PATH=f"{self.root}:{os.environ['PATH']}",
                        NIX_TEST_LOG=str(self.log))

    def run_command(self, *arguments, **environment):
        return subprocess.run(["bash", str(COMMAND), *arguments], text=True,
                              capture_output=True, env=self.env | environment)

    def calls(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()]

    def run_in_terminal(self, *arguments, **environment):
        # The fake nix client never connects to a server or asks for a password.
        master, slave = os.openpty()
        try:
            return subprocess.run(["bash", str(COMMAND), *arguments], text=True,
                                  stdin=slave, stdout=slave, stderr=subprocess.PIPE,
                                  env=self.env | environment, timeout=15)
        finally:
            os.close(slave)
            os.close(master)

    def test_slade_check_uses_only_the_local_profile(self):
        result = self.run_command("deploy-check", FLAKE_HOST="slade")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in self.calls()], ["eval", "eval"])
        self.assertIn("path:/nix/store/fixture-source#rd05-slade.drvPath", self.calls()[-1])

    def test_host_build_dispatch(self):
        for host, output in [("slade", "slade-firmware"), ("tai-lung", "nixosConfigurations.tai-lung.config.system.build.toplevel")]:
            result = self.run_command("build", host)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(self.calls()[-1][1], "path:/nix/store/fixture-source#" + output)

    def test_slade_guards_before_build(self):
        for args in [("deploy", "--lan", "slade"), ("deploy", "--ssh", "slade"),
                     ("upgrade", "tai-lung", "image"), ("upgrade", "slade"),
                     ("upgrade", "slade", "image", "--force"), ("deploy", "slade", "--apply")]:
            self.assertEqual(self.run_command(*args).returncode, 2, args)
        for args in [("deploy", "slade"), ("deploy-route", "slade"), ("upgrade", "slade", str(COMMAND), "--apply")]:
            self.assertEqual(self.run_command(*args, CI="1").returncode, 2, args)
        self.assertFalse(self.log.exists())

    def test_deploy_check_only_evaluates_the_selected_activation(self):
        result = self.run_command("deploy-check", FLAKE_HOST="tai-lung")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in self.calls()], ["eval", "eval"])
        call = self.calls()[-1]
        self.assertIn("path:/nix/store/fixture-source#deploy.nodes.tai-lung", call)
        self.assertIn("allow-import-from-derivation", call)
        self.assertIn("node.profiles.system.path.drvPath", call[-1])
        self.assertIn("--no-write-lock-file", call)
        self.assertFalse((self.root / "pings").exists())

    def test_direct_lan_keeps_tailscale_login(self):
        result = self.run_in_terminal("deploy", "tai-lung", TEST_ENDPOINT="192.168.10.30:41641")
        self.assertEqual(result.returncode, 0, result.stderr)
        call = self.calls()[-1]
        self.assertEqual(call[call.index("--fast-connection") + 1], "true")
        self.assertNotIn("--hostname", call)
        self.assertNotIn("--ssh-user", call)
        self.assertIn("fixture.invalid", (self.root / "pings").read_text())

    def test_routed_or_public_peers_do_not_enable_fast_transfers(self):
        for endpoint in ("203.0.113.7:1234", "192.168.11.3:1234", "DERP(hel)"):
            result = self.run_in_terminal("deploy", "tai-lung", TEST_ENDPOINT=endpoint)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertNotIn("--fast-connection", self.calls()[-1])

    def test_public_ssh_uses_admin_without_mesh(self):
        result = self.run_in_terminal("deploy", "--ssh", FLAKE_HOST="tai-lung", NO_MESH="yes")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.root / "pings").exists())
        call = self.calls()[-1]
        for flag, value in [("--hostname", "example.org"), ("--ssh-user", "admin"),
                            ("--interactive-sudo", "true")]:
            self.assertEqual(call[call.index(flag) + 1], value)
        opts = next(arg for arg in call if arg.startswith("--ssh-opts="))
        self.assertIn("-p 9443", opts)
        self.assertIn("-i ~/.ssh/server", opts)
        self.assertIn("StrictHostKeyChecking=yes", opts)
        self.assertNotIn("--interactive", call)
        self.assertNotIn("--fast-connection", call)

    def test_public_ssh_requires_multiplexing_and_terminal(self):
        self.assertEqual(self.run_command("deploy", "--ssh", "tai-lung").returncode, 2)
        self.assertFalse(self.log.exists())
        result = self.run_in_terminal("deploy", "--ssh", "tai-lung", NO_PUBLIC_SSH="yes")
        self.assertEqual(result.returncode, 2)
        self.assertNotIn("run", [call[0] for call in self.calls()])

    def test_lan_preserves_deploy_key_and_checks_host_by_ip(self):
        (self.root / "socket.py").write_text(
            "from contextlib import nullcontext\n"
            "def create_connection(target, timeout):\n"
            "    assert target == ('192.168.10.30', 2202)\n"
            "    return nullcontext()\n"
        )
        for args in [("192.168.10.30",), ()]:
            result = self.run_command("deploy", "--lan", *args, "tai-lung", PYTHONPATH=str(self.root),
                                      TEST_ENDPOINT="192.168.10.30:41641", NO_MESH="yes" if args else "")
            self.assertEqual((self.root / "pings").exists(), not args)
            self.assertEqual(result.returncode, 0, result.stderr)
            call = self.calls()[-1]
            self.assertNotIn("--ssh-user", call)
            self.assertNotIn("--interactive", call)
            self.assertNotIn("--interactive-sudo", call)
            for flag, value in [("--hostname", "192.168.10.30"), ("--fast-connection", "true")]:
                self.assertEqual(call[call.index(flag) + 1], value)
            opts = next(arg for arg in call if arg.startswith("--ssh-opts="))
            self.assertIn("-p 2202", opts)
            self.assertIn("-i ~/.ssh/tai-lung-deploy", opts)
            self.assertIn("StrictHostKeyChecking=yes", opts)
            self.assertNotIn("HostKeyAlias", opts)

    def test_explicit_lan_does_not_fall_back(self):
        result = self.run_in_terminal("deploy", "--lan", "192.168.11.3", "tai-lung")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("LAN unavailable", result.stderr)
        self.assertFalse((self.root / "pings").exists())
        self.assertNotIn("run", [call[0] for call in self.calls()])

    def test_route_probe_never_deploys(self):
        result = self.run_command("deploy-route", FLAKE_HOST="tai-lung", TEST_ENDPOINT="192.168.10.30:41641")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("fastConnection=true", result.stderr)
        self.assertEqual([call[0] for call in self.calls()], ["eval", "eval", "eval"])

    def test_deploy_rejects_excluded_sources_before_probing(self):
        for args, env in [((), {"LAN_ONLY": "1"}), (("--lan", "192.168.10.30"), {"MESH_ONLY": "1"})]:
            result = self.run_command("deploy", *args, "tai-lung", **env)
            self.assertEqual(result.returncode, 2)
            self.assertIn("access.deployFrom", result.stderr)
            self.assertFalse((self.root / "pings").exists())
            self.assertNotIn("run", [call[0] for call in self.calls()])

    def test_missing_or_mismatched_mesh_requires_explicit_route(self):
        for env in [{"NO_MESH": "yes"}, {"MESH_ENDPOINT": "different.invalid"}, {"MESH_PROBE": "unknown"}]:
            for args in [(), ("--lan",)]:
                with self.subTest(env=env, args=args):
                    result = self.run_command("deploy", *args, "tai-lung", **env)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertFalse((self.root / "pings").exists())
                    self.assertNotIn("run", [call[0] for call in self.calls()])

    def test_mesh_without_probe_uses_normal_transfers_but_cannot_detect_lan(self):
        result = self.run_command("deploy", "tai-lung", MESH_PROBE="")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.calls()[-1][0], "run")
        self.assertNotIn("--fast-connection", self.calls()[-1])
        self.assertNotIn("--hostname", self.calls()[-1])
        result = self.run_command("deploy", "--lan", "tai-lung", MESH_PROBE="")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("LAN unavailable", result.stderr)
        self.assertEqual([call[0] for call in self.calls()].count("run"), 1)
        self.assertFalse((self.root / "pings").exists())

    def test_interactive_sudo_requires_a_terminal(self):
        for args in [(), ("--lan",)]:
            result = self.run_command("deploy", *args, "tai-lung", TEST_SUDO="yes")
            self.assertEqual(result.returncode, 2)
            self.assertIn("local terminal", result.stderr)
        self.assertNotIn("run", [call[0] for call in self.calls()])

    def test_deploy_is_disabled_in_ci_even_with_a_terminal(self):
        for flag in ["CI", "GITHUB_ACTIONS"]:
            with self.subTest(flag=flag):
                self.assertEqual(self.run_in_terminal("deploy", "tai-lung", **{flag: "true"}).returncode, 2)
                self.assertFalse(self.log.exists())

    def test_deploy_rejects_missing_ambiguous_or_option_like_nodes(self):
        for command in ["deploy", "deploy-check"]:
            for arguments in [(), ("--all",), ("tai-lung", "gru"), ("tai-lung.system",), ("a#b",)]:
                with self.subTest(command=command, arguments=arguments):
                    self.assertEqual(self.run_in_terminal(command, *arguments).returncode, 2)
                    self.assertFalse(self.log.exists())

    def test_deploy_without_terminal_uses_pinned_client_and_single_target(self):
        result = self.run_command("deploy", "tai-lung", FLAKE_HOST="gru")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.calls()[-1], [
            "run", "path:/nix/store/fixture-source#deploy-rs", "--no-write-lock-file",
            "--max-jobs", "1", "--cores", "6", "--",
            "path:/nix/store/fixture-source#tai-lung.system", "--",
            "--no-write-lock-file", "--show-trace", "--max-jobs", "1", "--cores", "6",
        ])

    def test_deploy_cpu_budget_is_rounded_down_with_minimum_one(self):
        for cpus, cores in [(1, 1), (2, 1), (3, 2), (4, 3), (7, 5), (8, 6), (9, 6), (32, 24)]:
            with self.subTest(cpus=cpus):
                result = self.run_in_terminal("deploy", "tai-lung", NIX_TEST_CPU_COUNT=str(cpus))
                self.assertEqual(result.returncode, 0, result.stderr)
                call = self.calls()[-1]
                client_end = call.index("--")
                build_start = call.index("--", client_end + 1) + 1
                for arguments in [call[:client_end], call[build_start:]]:
                    self.assertEqual(arguments.count("--cores"), 1)
                    self.assertEqual(arguments[arguments.index("--cores") + 1], str(cores))
                    self.assertEqual(arguments[arguments.index("--max-jobs") + 1], "1")

    def test_cpu_budget_does_not_apply_to_preflight_or_other_commands(self):
        for arguments in [("deploy-check", "tai-lung"), ("build", "environment"),
                          ("host", "gru"), ("eval",), ("check",), ("test", "pi-runtime")]:
            with self.subTest(arguments=arguments):
                start = len(self.calls()) if self.log.exists() else 0
                self.assertEqual(self.run_command(*arguments).returncode, 0)
                for call in self.calls()[start:]:
                    self.assertNotIn("--cores", call)
                    self.assertNotIn("--max-jobs", call)

    def test_missing_deploy_node_or_invalid_activation_prevents_deployment(self):
        result = self.run_in_terminal("deploy", "gru", NIX_TEST_DEPLOY_EVAL_EXIT="1")
        self.assertEqual(result.returncode, 1)
        self.assertEqual([call[0] for call in self.calls()], ["eval", "eval"])

    def test_deploy_propagates_client_failure(self):
        result = self.run_in_terminal("deploy", FLAKE_HOST="tai-lung", NIX_TEST_RUN_EXIT="42")
        self.assertEqual(result.returncode, 42)

    def test_deploy_preserves_private_source_override_in_all_nix_commands(self):
        upstream = self.root / "private source"
        upstream.mkdir()
        (upstream / "flake.nix").write_text("{}")
        result = self.run_in_terminal("deploy", "tai-lung", FLAKE_SKINEM_SOURCE=str(upstream))
        self.assertEqual(result.returncode, 0, result.stderr)
        expected = ["--override-input", "skinem", "path:/nix/store/fixture-override"]
        for request in self.calls()[-3:-1]:
            index = request.index("--override-input")
            self.assertEqual(request[index:index + 3], expected)
        invocation = self.calls()[-1]
        positions = [i for i, arg in enumerate(invocation) if arg == "--override-input"]
        self.assertEqual(len(positions), 2)
        for index in positions:
            self.assertEqual(invocation[index:index + 3], expected)

    def test_eval_does_not_build_or_update_lock(self):
        self.assertEqual(self.run_command("eval").returncode, 0)
        self.assertEqual(self.calls()[-1], ["flake", "check", "path:/nix/store/fixture-source",
                                          "--no-write-lock-file", "--show-trace", "--no-build",
                                          "--option", "allow-import-from-derivation", "false"])

    def test_full_check_builds_checks_without_activation(self):
        self.assertEqual(self.run_command("check").returncode, 0)
        self.assertEqual(self.calls()[-1][:2], ["flake", "check"])
        self.assertNotIn("--no-build", self.calls()[-1])

    def test_list_checks_evaluates_only_the_names_for_this_system(self):
        result = self.run_command("test", "--list")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["pi-runtime", "sanctum-invariants"])
        self.assertEqual([call[0] for call in self.calls()], ["eval", "eval", "eval"])
        self.assertEqual(self.calls()[-1], ["eval", "--json", "path:/nix/store/fixture-source#checks.x86_64-linux",
                                           "--no-write-lock-file", "--option", "allow-import-from-derivation", "false",
                                           "--apply", "builtins.attrNames"])

    def test_build_a_single_named_check_from_the_snapshot(self):
        result = self.run_command("test", "sanctum-invariants")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([call[0] for call in self.calls()], ["eval", "eval", "build"])
        self.assertEqual(self.calls()[-1], ["build", "path:/nix/store/fixture-source#checks.x86_64-linux.sanctum-invariants",
                                           "--no-write-lock-file", "--show-trace", "--out-link",
                                           f"{self.root}/.devenv/builds/check-sanctum-invariants"])

    def test_check_build_failure_is_propagated(self):
        result = self.run_command("test", "missing", NIX_TEST_BUILD_EXIT="42")
        self.assertEqual(result.returncode, 42)

    def test_package_build_has_a_separate_ignored_result(self):
        self.assertEqual(self.run_command("build", "environment").returncode, 0)
        self.assertEqual(self.calls()[-1], ["build", "path:/nix/store/fixture-source#environment",
                                          "--no-write-lock-file", "--show-trace", "--out-link",
                                          f"{self.root}/.devenv/builds/environment"])

    def test_host_argument_overrides_profile_without_switching(self):
        self.assertEqual(self.run_command("host", "gru", FLAKE_HOST="aku").returncode, 0)
        self.assertEqual(self.calls()[-1][0], "build")
        self.assertIn("#nixosConfigurations.gru.config.system.build.toplevel", self.calls()[-1][1])

    def test_router_requires_an_explicit_firmware_target(self):
        for name in ("edge", "rd05"):
            with self.subTest(name=name):
                result = self.run_command("host", name)
                self.assertEqual(result.returncode, 2)
                self.assertIn("No firmware target", result.stderr)
                self.assertFalse(any(call[0] == "build" for call in self.calls()))
        self.assertEqual(self.run_command("host", "slade").returncode, 0)
        self.assertEqual(self.calls()[-1][1], "path:/nix/store/fixture-source#slade-firmware")

    def test_new_host_works_without_a_new_command_case(self):
        self.assertEqual(self.run_command("host", "server-5").returncode, 0)
        self.assertIn("#nixosConfigurations.server-5.", self.calls()[-1][1])

    def test_host_profile_is_used_when_no_argument_is_given(self):
        self.assertEqual(self.run_command("host", FLAKE_HOST="tai-lung").returncode, 0)
        self.assertIn("#nixosConfigurations.tai-lung.", self.calls()[-1][1])

    def test_invalid_arguments_fail_before_calling_nix(self):
        for arguments in [("build",), ("build", "--impure"), ("build", "a", "b"),
                          ("test",), ("test", "--list", "a"), ("test", "a", "b"), ("test", "--impure"),
                          ("test", "a.b"), ("test", "a#b"), ("test", "../a"), ("test", ""),
                          ("host",), ("host", "unknown"), ("host", "../gru"), ("host", "--impure"), ("host", "gru", "aku"), ("switch",)]:
            with self.subTest(arguments=arguments):
                self.assertEqual(self.run_command(*arguments).returncode, 2)
                self.assertFalse(self.log.exists())

    def test_nix_failure_is_propagated(self):
        self.assertEqual(self.run_command("eval", NIX_TEST_EXIT="42").returncode, 42)

    def test_local_commands_use_a_filtered_private_checkout_without_updating_the_lock(self):
        upstream = self.root / "private source"
        upstream.mkdir()
        (upstream / "flake.nix").write_text("{}")
        for arguments in [("eval",), ("check",), ("test", "--list"), ("test", "pi-runtime"),
                          ("build", "environment"), ("host", "gru")]:
            with self.subTest(arguments=arguments):
                self.assertEqual(self.run_command(*arguments, FLAKE_SKINEM_SOURCE=str(upstream)).returncode, 0)
                call = self.calls()[-1]
                position = call.index("--override-input")
                self.assertEqual(call[position:position + 3], ["--override-input", "skinem", "path:/nix/store/fixture-override"])
                self.assertIn("--no-write-lock-file", call)

    def test_invalid_private_checkout_fails_before_calling_nix(self):
        for source in ["relative/path", str(self.root / "missing")]:
            with self.subTest(source=source):
                self.assertEqual(self.run_command("eval", FLAKE_SKINEM_SOURCE=source).returncode, 2)
                self.assertFalse(self.log.exists())


if __name__ == "__main__":
    unittest.main()
