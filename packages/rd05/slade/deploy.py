import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import resource
import select
import shlex
import subprocess
import sys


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


def credentials(directory):
    if not re.fullmatch(r'[a-zA-Z0-9_./-]+', directory) or '..' in Path(directory).parts or directory.startswith(('/', '-')):
        raise ValueError('invalid Gru directory')
    spec = root / 'hosts/slade/secrets/secretspec.toml'
    wrapper = Path.home() / '.local/bin/agent-keys'
    nodes = json.loads((root / 'flake.lock').read_text())['nodes']
    rev = nodes[nodes['root']['inputs']['nixpkgs']]['locked']['rev']
    if not re.fullmatch('[a-f0-9]{40}', rev):
        raise ValueError('invalid nixpkgs revision')
    source = 'github:NixOS/nixpkgs/' + rev
    command = f'''set -eu
cd "$HOME/{directory}"
test "$(sha256sum secretspec.toml | cut -d' ' -f1)" = {digest(spec)}
test -f router.enc.yaml && test ! -L router.enc.yaml || exit 1
unset wifi_psk root_hash
export AGENT_KEYS_SPEC="$PWD/secretspec.toml"
export SECRETSPEC_REASON='Provision Slade Wi-Fi and administrator password over verified SSH'
exec nix shell --max-jobs 0 {source}#secretspec {source}#sops --command bash -s -- run slade -- bash -c 'printf "%s\\n%s\\n" "$wifi_psk" "$root_hash"'
'''
    result = subprocess.run([*ssh, 'ds2@gru', 'bash -c ' + shlex.quote(command)],
                            input=wrapper.read_bytes(), stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL, timeout=160)
    if result.returncode or result.stdout.count(b'\n') != 2 or not result.stdout.endswith(b'\n'):
        raise RuntimeError('Gru could not resolve the Slade profile')
    return payload(*result.stdout.decode('ascii').split('\n')[:2])


def receiver(profile, mode):
    gateway = json.loads((profile.parent / 'rd05-home-lan/lan.json').read_text())['gateway']
    header = {'gateway': gateway, 'mode': mode, 'admin_digest': digest(profile / 'etc/dropbear/authorized_keys'),
              **{name: (profile / 'etc/config' / name).read_text() for name in ('wireless', 'dhcp', 'firewall')}}
    script = ''.join(f'{key}={shlex.quote(value)}\n' for key, value in header.items())
    return gateway, script + (here / 'apply.sh').read_text()


def expect(proc, message, timeout):
    if not select.select([proc.stdout], [], [], timeout)[0] or proc.stdout.readline() != message + b'\n':
        raise RuntimeError('unexpected router state')


def transaction(proc, get_credentials):
    expect(proc, b'READY', 220)
    if get_credentials:
        proc.stdin.write(get_credentials())
        proc.stdin.flush()
        expect(proc, b'RADIOS_UP', 100)
        proc.stdin.write(b'CONFIRM\n')
        proc.stdin.flush()
        expect(proc, b'CONFIRMED', 30)
    if proc.wait(timeout=10):
        raise RuntimeError('router command failed')


def main():
    parser = argparse.ArgumentParser(description='Check Slade over SSH. Only --apply requests secrets and changes the device.')
    parser.add_argument('--apply', action='store_true')
    parser.add_argument('--gru-secrets', default='flake/hosts/slade/secrets', help='directory relative to the Gru home directory')
    args = parser.parse_args()
    if args.apply and (os.environ.get('CI') or os.environ.get('GITHUB_ACTIONS')):
        parser.error('deployment is disabled in CI')
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    os.environ.update(SSH_ASKPASS=str(Path.home()/'.local/bin/agent-askpass'), SSH_ASKPASS_REQUIRE='force')
    gateway, script = receiver(root / '.devenv/builds/rd05-slade', 'apply' if args.apply else 'check')
    with subprocess.Popen(router_command(gateway, args.apply, bootstrap), stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0) as proc:
        try:
            proc.stdin.write(script.encode() + b'\nSLADE_END\n')
            transaction(proc, (lambda: credentials(args.gru_secrets)) if args.apply else None)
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
    connection = f'exec nc {gateway} 22'
    if wired:
        connection = f'ip -4 route get {gateway} | grep -q "^{gateway} dev eno2 " || exit 1; ' + connection
    proxy = shlex.join([*ssh, 'ds2@gru', connection])
    return [*ssh, '-F', '/dev/null', '-o', 'ProxyCommand=' + proxy, '-o', 'HostKeyAlias=slade.lan',
               '-o', 'IdentitiesOnly=yes', '-i', str(Path.home()/'.ssh/rd05_ed25519'),
               '-o', 'PreferredAuthentications=publickey', 'root@' + gateway, 'sh -c ' + shlex.quote(script)]


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, KeyError):
        sys.exit('Slade check or deployment failed. Check the SSH trust, profile and device state before retrying.')
