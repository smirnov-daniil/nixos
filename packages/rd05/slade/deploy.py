import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import resource
import select
import shlex
import socket
import subprocess
import sys
import tempfile


here = Path(__file__).resolve().parent
root = here.parents[2]
ssh = ['ssh', '-Ta', '-o', 'StrictHostKeyChecking=yes', '-o', 'UpdateHostKeys=no',
       '-o', 'ClearAllForwardings=yes', '-o', 'ControlMaster=no', '-o', 'ControlPath=none',
       '-o', 'ConnectTimeout=20', '-o', 'ServerAliveInterval=10', '-o', 'ServerAliveCountMax=3']


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def payload(psk, hashed):
    if not isinstance(psk, str) or not re.fullmatch(r'[ -~]{8,63}', psk):
        raise ValueError('invalid Wi-Fi passphrase')
    if not isinstance(hashed, str) or not re.fullmatch(r'\$6\$[./A-Za-z0-9]{1,16}\$[./A-Za-z0-9]{86}', hashed):
        raise ValueError('invalid SHA-512 crypt hash')
    return f'{psk}\n{hashed}\n'.encode('ascii')


def agent_keys():
    return Path.home() / '.local/bin/agent-keys'


def credentials():
    directory = root / 'hosts/slade/secrets'
    spec = directory / 'secretspec.toml'
    encrypted = directory / 'router.enc.yaml'
    if any(not path.is_file() or path.is_symlink() for path in (spec, encrypted)):
        raise ValueError('invalid Slade secrets directory')
    nodes = json.loads((root / 'flake.lock').read_text())['nodes']
    rev = nodes[nodes['root']['inputs']['nixpkgs']]['locked']['rev']
    if not re.fullmatch('[a-f0-9]{40}', rev):
        raise ValueError('invalid nixpkgs revision')
    source = 'github:NixOS/nixpkgs/' + rev
    env = os.environ.copy()
    for name in ('wifi_psk', 'root_hash'):
        env.pop(name, None)
    env.update(AGENT_KEYS_SPEC=str(spec), SECRETSPEC_REASON='Provision Slade Wi-Fi and administrator password over verified SSH')
    command = ['nix', 'shell', '--max-jobs', '0', source + '#secretspec', source + '#sops',
               '--command', str(agent_keys()), 'run', 'slade', '--', 'bash', '-c', 'printf "%s\\n%s\\n" "$wifi_psk" "$root_hash"']
    result = subprocess.run(command, cwd=directory, env=env, stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=160)
    if result.returncode or result.stdout.count(b'\n') != 2 or not result.stdout.endswith(b'\n'):
        raise RuntimeError('Gru could not resolve the Slade profile')
    return payload(*result.stdout.decode('ascii').split('\n')[:2])


def receiver(profile, mode):
    gateway = json.loads((profile.parent / 'rd05-home-lan/lan.json').read_text())['gateway']
    settings = json.loads((profile.parent / 'rd05-home-lan/settings.json').read_text())
    if settings['passwordSecret'] != 'wifi_psk':
        raise ValueError('unsupported SecretSpec mapping')
    header = {'gateway': gateway, 'mode': mode, 'admin_digest': digest(profile / 'etc/dropbear/authorized_keys'),
              'password_auth': 'on' if settings['passwordAuthentication'] else 'off',
              'packages': ' '.join(settings['packages']),
              **{name: (profile / 'etc/config' / name).read_text() for name in ('wireless', 'dhcp', 'firewall')}}
    script = ''.join(f'{key}={shlex.quote(value)}\n' for key, value in header.items())
    return gateway, script + (here / 'apply.sh').read_text()


def expect(proc, message, timeout):
    if not select.select([proc.stdout], [], [], timeout)[0] or proc.stdout.readline() != message + b'\n':
        raise RuntimeError('unexpected router state')


def transaction(proc, get_credentials, reconnect=None):
    expect(proc, b'READY', 220)
    if get_credentials:
        proc.stdin.write(get_credentials())
        proc.stdin.flush()
        expect(proc, b'RADIOS_UP', 100)
        if reconnect:
            reconnect()
        proc.stdin.write(b'CONFIRM\n')
        proc.stdin.flush()
        expect(proc, b'CONFIRMED', 30)
    if proc.wait(timeout=10):
        raise RuntimeError('router command failed')


def upgrade(gateway, profile, image, apply):
    if not image.is_file() or image.stat().st_size > 0x820000:
        raise ValueError('invalid image')
    data = image.read_bytes()
    checksum = hashlib.sha256(data).hexdigest()
    with tempfile.TemporaryDirectory() as tmp:
        public = Path(tmp) / 'firmware.pub'
        public.write_bytes(b'untrusted comment: RD05 firmware\n' + (profile.parent / 'rd05-home-lan/firmware.pub').read_bytes().strip() + b'\n')
        verifier = root / '.devenv/builds/rd05-release/bin/rd05-release'
        verified = subprocess.check_output([verifier, 'verify', image.resolve(), '--public', public, '--profile', profile])
        if not verified.startswith(checksum.encode() + b' '):
            raise ValueError('image changed')
        trust = digest(public)
    boot = 'cat /proc/sys/kernel/random/boot_id'
    checks = f'''set -eu
test "$(cat /tmp/sysinfo/board_name)" = xiaomi,r4-rd05
test "$(uci -q get 'system.@system[0].hostname')" = slade
test "$(uci -q get network.lan.ipaddr)" = {gateway}
test "$(sha256sum /rom/etc/rd05/firmware.pub | cut -d' ' -f1)" = {trust}
test "$(sha256sum /rom/etc/dropbear/authorized_keys | cut -d' ' -f1)" = {digest(profile / 'etc/dropbear/authorized_keys')}
grep -q ' 002f0000 00010000 "kernel"$' /proc/mtd
grep -q ' 00530000 00010000 "rootfs"$' /proc/mtd
grep -q ' 00780000 00010000 "rootfs_data"$' /proc/mtd
'''
    script = checks + f'''umask 077
awk '$2=="/tmp" && $3=="tmpfs" {{ok=1}} END{{exit !ok}}' /proc/mounts
awk '/MemAvailable:/ {{ok=$2>24576}} END{{exit !ok}}' /proc/meminfo
test ! -e /tmp/slade-apply
d=$(mktemp -d /tmp/slade-upgrade.XXXXXX)
trap 'rm -f "$d/image.bin"; rmdir "$d"' EXIT
cat > "$d/image.bin"
test "$(sha256sum "$d/image.bin" | cut -d' ' -f1)" = {checksum}
/sbin/sysupgrade -T -n "$d/image.bin" >&2
{boot}
'''
    if apply:
        script += 'exec /sbin/sysupgrade -n "$d/image.bin" >&2\n'
    result = subprocess.run(router_command(gateway, apply, script), input=data, stdout=subprocess.PIPE, timeout=420)
    previous = result.stdout.strip()
    if not re.fullmatch(rb'[a-f0-9-]{36}', previous) or result.returncode not in ((0, 255) if apply else (0,)):
        raise RuntimeError('upgrade validation failed')
    if not apply:
        print(f'Slade verified {checksum}; no installation requested')
        return
    print('Upgrade requested. After reboot, press Enter to verify Slade. Do not retry flashing on disconnect.', flush=True)
    input()
    for name in ('network', 'dhcp', 'wireless', 'firewall'):
        checks += f"""test "$(sha256sum /rom/etc/config/{name} | cut -d' ' -f1)" = {digest(profile / 'etc/config' / name)}\n"""
    current = subprocess.check_output(router_command(gateway, True, checks + boot), timeout=220).strip()
    if not re.fullmatch(rb'[a-f0-9-]{36}', current) or current == previous:
        raise RuntimeError('reboot not confirmed')
    print('Slade reboot and ROM profile verified. Check live settings separately.')


def main():
    parser = argparse.ArgumentParser(description='Check Slade over SSH. Only --apply changes the device.')
    commands = parser.add_subparsers(dest='action', required=True)
    settings = commands.add_parser('settings', allow_abbrev=False)
    firmware = commands.add_parser('upgrade', allow_abbrev=False)
    firmware.add_argument('image', type=Path)
    for command in (settings, firmware):
        command.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    if os.environ.get('CI') or os.environ.get('GITHUB_ACTIONS'):
        parser.error('deployment is disabled in CI')
    if socket.gethostname() != 'gru':
        parser.error('run on Gru; connect over Tailscale with ssh -a ds2@gru')
    if args.action == 'settings' and args.apply and not os.access(agent_keys(), os.X_OK):
        parser.error('install ~/.local/bin/agent-keys on Gru before applying settings')
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    profile = root / '.devenv/builds/rd05-slade'
    gateway, script = receiver(profile, 'apply' if args.apply else 'check')
    if args.action == 'upgrade':
        if args.apply and not sys.stdin.isatty():
            parser.error('firmware installation requires an interactive terminal')
        return upgrade(gateway, profile, args.image, args.apply)
    with subprocess.Popen(router_command(gateway, args.apply, bootstrap), stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0) as proc:
        try:
            proc.stdin.write(script.encode() + b'\nSLADE_END\n')
            def reconnect():
                subprocess.run(router_command(gateway, True, 'test "$(cat /tmp/sysinfo/board_name)" = xiaomi,r4-rd05'),
                               stdin=subprocess.DEVNULL, check=True, timeout=180)
            transaction(proc, credentials if args.apply else None, reconnect)
        finally:
            proc.stdin.close()
            if proc.poll() is None:
                try:
                    proc.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    proc.kill()
    print('Slade settings confirmed' if args.apply else 'Slade preflight passed; no secrets requested')


bootstrap = """set -eu
script=
while IFS= read -r line; do
  if [ "$line" = SLADE_END ]; then exec sh -c "$script"; fi
  script="$script$line
"
done
exit 1"""


def router_command(gateway, wired, script):
    if not re.fullmatch(r'192\.168\.[0-9]{1,3}\.1', gateway):
        raise ValueError('invalid gateway')
    bind = []
    if wired:
        route = subprocess.check_output(['ip', '-4', 'route', 'get', gateway], text=True).split()
        if route[:3] != [gateway, 'dev', 'eno2']:
            raise RuntimeError('connect Gru directly to Slade over eno2')
        bind = ['-B', 'eno2']
    return [*ssh, '-F', '/dev/null', *bind, '-o', 'HostKeyAlias=slade.lan',
            '-o', 'IdentityAgent=none', '-o', 'IdentitiesOnly=yes', '-i', str(Path.home() / '.ssh/slade'),
            '-o', 'PreferredAuthentications=publickey', 'root@' + gateway, 'sh -c ' + shlex.quote(script)]


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, KeyError, EOFError):
        sys.exit('Slade operation not confirmed. Check SSH trust, the profile and device state before retrying.')
