import hashlib
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


path = Path(__file__).resolve().parents[2] / 'packages/rd05/slade/deploy.py'
spec = importlib.util.spec_from_file_location('slade', path)
slade = importlib.util.module_from_spec(spec)
spec.loader.exec_module(slade)


class SladeTests(unittest.TestCase):
    def test_bootstrap_preserves_stdin(self):
        data = b"value='fixture'\nprintf '%s\\n' \"$value\"\ncat\nSLADE_END\nafter\n"
        result = subprocess.check_output(['sh', '-c', slade.bootstrap], input=data)
        self.assertEqual(result, b'fixture\nafter\n')

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.profile = Path(tmp.name) / 'rd05-slade'
        self.profile.mkdir()
        lan = self.profile.parent / 'rd05-home-lan'
        lan.mkdir()
        (lan / 'firmware.pub').write_text('fixture')
        self.image = self.profile / 'signed.bin'
        self.image.write_bytes(b'fixture')
        self.digest = hashlib.sha256(self.image.read_bytes()).hexdigest().encode() + b' signed.bin'
        for name in ['config/network', 'config/dhcp', 'config/firewall', 'config/wireless', 'dropbear/authorized_keys']:
            file = self.profile / 'etc' / name
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text('fixture')

    def upgrade(self, apply):
        slade.upgrade('192.168.31.1', self.profile, self.image, apply)

    def assert_rejected(self, action, host, env, message):
        with (
            patch.dict(slade.os.environ, env, clear=True),
            patch.object(slade.socket, 'gethostname', return_value=host),
            patch('sys.argv', ['deploy.py', *action]),
            patch.object(slade, 'receiver') as receiver,
            patch('sys.stderr') as error,
            self.assertRaises(SystemExit),
        ):
            slade.main()
        receiver.assert_not_called()
        self.assertIn(message, str(error.write.call_args_list))

    def test_gru_only(self):
        for action in (['settings'], ['settings', '--apply'], ['upgrade', 'image']):
            self.assert_rejected(action, 'other', {}, 'run on Gru')

    def test_ci_blocks_deployment_on_gru(self):
        for flag in ('CI', 'GITHUB_ACTIONS'):
            for action in (['settings'], ['settings', '--apply'], ['upgrade', 'image', '--apply']):
                with self.subTest(flag=flag, action=action):
                    self.assert_rejected(action, 'gru', {flag: 'true'}, 'deployment is disabled in CI')

    def test_direct_ssh(self):
        command = slade.router_command('192.168.31.1', False, 'true')
        self.assertIn(str(Path.home() / '.ssh/slade'), command)
        self.assertIn('HostKeyAlias=slade.lan', command)
        self.assertIn('StrictHostKeyChecking=yes', command)
        self.assertIn('PreferredAuthentications=publickey', command)
        self.assertIn('root@192.168.31.1', command)
        self.assertNotIn('ProxyCommand', ' '.join(command))
        self.assertNotIn('-B', command)

    def test_settings_and_confirmation_allow_wifi(self):
        with (
            patch.object(slade.socket, 'gethostname', return_value='gru'),
            patch.dict(slade.os.environ, {'SLADE_AGENT_KEYS': slade.sys.executable}, clear=True),
            patch('sys.argv', ['deploy.py', 'settings', '--apply']),
            patch.object(slade.resource, 'setrlimit'),
            patch.object(slade, 'receiver', return_value=('192.168.31.1', 'fixture')),
            patch.object(slade, 'transaction', side_effect=lambda proc, credentials, reconnect: reconnect()),
            patch.object(subprocess, 'check_output', return_value='192.168.31.1 dev wlan0') as route,
            patch.object(subprocess, 'Popen') as first,
            patch.object(subprocess, 'run') as second,
        ):
            slade.main()
        route.assert_called_once_with(['ip', '-4', 'route', 'get', '192.168.31.1'], text=True)
        sent = first.return_value.__enter__.return_value.stdin.write.call_args.args[0]
        self.assertTrue(sent.startswith(b'wired=0\n'))
        for ssh in (first, second):
            ssh.assert_called_once()
            command = ssh.call_args.args[0]
            self.assertIn('root@192.168.31.1', command)
            self.assertNotIn('-B', command)

    def test_upgrade_refuses_wifi_before_ssh(self):
        with patch.object(subprocess, 'check_output', side_effect=[self.digest, '192.168.31.1 dev wlan0']), patch.object(subprocess, 'run') as ssh:
            with self.assertRaisesRegex(RuntimeError, 'eno2'):
                self.upgrade(True)
            ssh.assert_not_called()

    def test_refuse_non_direct_routes(self):
        for route in ['192.168.31.1 dev wlan0', '192.168.31.1 via 10.1.1.1 dev eno2', '192.168.31.1 dev eno20']:
            with patch.object(subprocess, 'check_output', return_value=route), self.assertRaisesRegex(RuntimeError, 'eno2'):
                slade.router_command('192.168.31.1', True, 'true')

    def test_apply_requires_project_wrapper_before_ssh(self):
        with patch.object(slade.socket, 'gethostname', return_value='gru'), patch.dict(slade.os.environ, {}, clear=True), patch('sys.argv', ['deploy.py', 'settings', '--apply']), patch.object(slade, 'receiver') as receiver, patch('sys.stderr') as error, self.assertRaises(SystemExit):
            slade.main()
        receiver.assert_not_called()
        self.assertIn('project devenv shell', str(error.write.call_args_list))

    def test_local_credentials(self):
        with patch.object(subprocess, 'run') as resolve, patch.dict(slade.os.environ, SLADE_AGENT_KEYS='/fixture/bin/agent-keys', wifi_psk='ignored', root_hash='ignored'):
            sample = slade.payload('test-password', '$6$salt$' + 'A' * 86)
            resolve.return_value = subprocess.CompletedProcess([], 0, sample)
            self.assertEqual(slade.credentials(), sample)
            command = resolve.call_args.args[0]
            self.assertEqual(command[:4], ['/fixture/bin/agent-keys', 'run', 'slade', '--'])
            self.assertNotIn('nix', command)
            self.assertNotIn('ssh', command)
            self.assertEqual(resolve.call_args.kwargs['cwd'], slade.root / 'hosts/slade/secrets')
            for name in ('wifi_psk', 'root_hash'):
                self.assertNotIn(name, resolve.call_args.kwargs['env'])

    def test_bad_image_never_contacts_router(self):
        with patch.object(subprocess, 'check_output', return_value=b'unexpected'), patch.object(subprocess, 'run') as ssh:
            with self.assertRaises(ValueError):
                self.upgrade(True)
            ssh.assert_not_called()

    def test_preflight_has_no_install_command(self):
        with patch.object(subprocess, 'check_output', return_value=self.digest), patch.object(subprocess, 'run') as ssh:
            ssh.return_value = subprocess.CompletedProcess([], 0, b'a' * 36)
            self.upgrade(False)
            command = ssh.call_args.args[0][-1]
            self.assertIn('/sbin/sysupgrade -T -n', command)
            self.assertEqual(command.count('/sbin/sysupgrade'), 1)
            self.assertEqual(ssh.call_args.kwargs['input'], self.image.read_bytes())

    def test_apply_requires_ethernet_and_a_new_boot(self):
        with patch.object(subprocess, 'check_output', side_effect=[self.digest, '192.168.31.1 dev eno2 src 192.168.31.140', '192.168.31.1 dev eno2 src 192.168.31.140', b'a' * 36]), patch.object(subprocess, 'run') as ssh, patch('builtins.input', return_value=''):
            ssh.return_value = subprocess.CompletedProcess([], 255, b'a' * 36)
            with self.assertRaisesRegex(RuntimeError, 'reboot not confirmed'):
                self.upgrade(True)
            command = ssh.call_args.args[0]
            self.assertEqual(command[command.index('-B') + 1], 'eno2')
            self.assertLess(command[-1].index('/sbin/sysupgrade -T -n'), command[-1].index('exec /sbin/sysupgrade -n'))
            self.assertNotIn(' -F ', command[-1])
            ssh.assert_called_once()
