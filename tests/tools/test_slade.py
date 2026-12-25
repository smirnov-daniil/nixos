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
        with patch.object(subprocess, 'check_output', side_effect=[self.digest, b'a' * 36]), patch.object(subprocess, 'run') as ssh, patch('builtins.input', return_value=''):
            ssh.return_value = subprocess.CompletedProcess([], 255, b'a' * 36)
            with self.assertRaisesRegex(RuntimeError, 'reboot not confirmed'):
                self.upgrade(True)
            command = ssh.call_args.args[0]
            self.assertIn('dev eno2', ' '.join(command))
            self.assertLess(command[-1].index('/sbin/sysupgrade -T -n'), command[-1].index('exec /sbin/sysupgrade -n'))
            self.assertNotIn(' -F ', command[-1])
            ssh.assert_called_once()
