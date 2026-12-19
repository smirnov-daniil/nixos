from pathlib import Path
import stat
import tempfile
import tomllib
import unittest

from setup import configure


class SetupTests(unittest.TestCase):
    def test_merge_preserves_personal_settings_and_is_idempotent(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "config.toml"
            original = ('# personal settings\nmodel = "personal-model"\n'
                        '[mcp_servers.existing]\ncommand = "personal-command"\n')
            path.write_text(original)
            command = "/nix/store/example/bin/luna-decisions-mcp"
            self.assertTrue(configure(path, command))
            config = tomllib.loads(path.read_text())
            self.assertEqual(config["model"], "personal-model")
            self.assertEqual(config["mcp_servers"]["existing"]["command"], "personal-command")
            self.assertIn("# personal settings", path.read_text())
            server = config["mcp_servers"]["luna-decisions"]
            self.assertEqual(server["command"], command)
            self.assertIn("OPENAI_API_KEY", server["env_vars"])
            self.assertNotIn("env", server)
            backups = list(path.parent.glob("*.before-luna-decisions-*"))
            self.assertEqual(len(backups), 1)
            self.assertEqual(backups[0].read_text(), original)
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(backups[0].stat().st_mode), 0o600)
            self.assertFalse(configure(path, command))
            self.assertEqual(len(list(path.parent.glob("*.before-luna-decisions-*"))), 1)

    def test_existing_server_preferences_are_preserved_on_update(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "config.toml"
            path.write_text('[mcp_servers.luna-decisions]\ncommand = "/old/luna-decisions-mcp"\n'
                            'tool_timeout_sec = 90\nenv_vars = ["CUSTOM_VAR"]\n')
            configure(path, "/new/luna-decisions-mcp")
            server = tomllib.loads(path.read_text())["mcp_servers"]["luna-decisions"]
            self.assertEqual(server["tool_timeout_sec"], 90)
            self.assertIn("CUSTOM_VAR", server["env_vars"])

    def test_symlink_and_name_collision_are_not_overwritten(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "config.toml"
            target = Path(directory) / "managed.toml"
            target.write_text("# managed\n")
            path.symlink_to(target)
            with self.assertRaisesRegex(ValueError, "symlink"):
                configure(path, "/new/luna-decisions-mcp")
            self.assertEqual(target.read_text(), "# managed\n")
            path.unlink()
            for original in ('[mcp_servers.luna-decisions]\nurl = "https://example.com"\n',
                             '[mcp_servers.luna-decisions]\ncommand = "other-server"\n'):
                path.write_text(original)
                with self.assertRaisesRegex(ValueError, "already used"):
                    configure(path, "/new/luna-decisions-mcp")
                self.assertEqual(path.read_text(), original)


if __name__ == "__main__":
    unittest.main()
