import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import tempfile


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run(*args, codes=(0,)):
    result = subprocess.run(args, stdout=subprocess.PIPE, timeout=30)
    require(result.returncode in codes, f'{args[0]} failed')
    return result.stdout


def inspect_image(image, public):
    data = image.read_bytes()
    require(data[:12] == bytes.fromhex('6373366380cf000000060000') and data[0x2f0000:0x2f0004] == b'hsqs', 'invalid RD05 layout')
    meta = json.loads(run('fwtool', '-i', '-', image))
    version = meta['version']
    require(version['target'] == 'realtek/rtl8197f' and version['board'] == 'xiaomi_r4_rd05' and 'xiaomi,r4-rd05' in meta['supported_devices'], 'wrong device')
    embedded = run('unsquashfs', '-processors', '1', '-offset', '3080192', '-cat', image, 'etc/rd05/firmware.pub')
    lines = embedded.splitlines()
    require(len(lines) == 2 and re.fullmatch(rb'RW[Q-T][A-Za-z0-9+/]{53}', lines[1]), 'missing firmware trust key')
    require(public.read_bytes().splitlines()[1:] == lines[1:], 'firmware trust key mismatch')


def extract(data, directory):
    payload = directory / 'payload'
    cert = directory / 'signature'
    payload.write_bytes(data)
    run('fwtool', '-s', cert, '-t', payload)
    require(cert.stat().st_size > 0, 'missing signature')
    return payload, cert


def verify(data, public, directory):
    payload, cert = extract(data, directory)
    run('ucert', '-V', '-m', payload, '-c', cert, '-p', public)
    return payload.read_bytes()


def release(args, work):
    require(args.image.is_file() and args.image.stat().st_size <= 14336 * 1024, 'invalid image size')
    data = args.image.read_bytes()
    public = work / 'firmware.pub'
    public.write_bytes(args.public.read_bytes())
    fingerprint = run('usign', '-F', '-p', public).strip()
    require(re.fullmatch(rb'[0-9a-f]{16}', fingerprint), 'invalid public fingerprint')
    if args.action == 'verify':
        verify(data, public, work)
        inspect_image(work / 'payload', public)
        if args.profile:
            for name in ('config/network', 'config/firewall', 'config/dhcp', 'config/wireless',
                         'dropbear/authorized_keys', 'uci-defaults/zz-slade', 'uci-defaults/zz-rd05-lab'):
                embedded = run('unsquashfs', '-processors', '1', '-offset', '3080192', '-cat', work / 'payload', 'etc/' + name)
                require(embedded == (args.profile / 'etc' / name).read_bytes(), 'profile mismatch: ' + name)
    else:
        require(hashlib.sha256(data).hexdigest() == args.sha256, 'unexpected input SHA-256')
        info = args.secret.lstat()
        require(stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid() and not info.st_mode & 0o077, 'expected an owner-only signing key')
        require(not args.secret.resolve().is_relative_to('/nix/store'), 'private keys must stay outside the Nix store')
        require(run('usign', '-F', '-s', args.secret).strip() == fingerprint, 'wrong signing key')
        require(not args.output.exists() and not args.output.is_symlink(), 'output already exists')
        payload, cert = extract(data, work)
        inspect_image(payload, public)
        cert.unlink()
        sig = work / 'payload.sig'
        run('ucert', '-I', '-c', cert, '-p', public, '-s', args.secret)
        run('usign', '-S', '-m', payload, '-s', args.secret, '-x', sig)
        before = cert.stat().st_size
        run('ucert', '-A', '-c', cert, '-x', sig, codes=(0, 1))
        require(cert.stat().st_size > before, 'signature not appended')
        signed = work / 'signed'
        signed.write_bytes(payload.read_bytes())
        run('fwtool', '-S', cert, signed)
        data = signed.read_bytes()
        check = work / 'check'
        check.mkdir()
        require(verify(data, public, check) == payload.read_bytes(), 'signed payload mismatch')
        with args.output.open('xb') as output:
            output.write(data)
    print(hashlib.sha256(data).hexdigest(), args.image if args.action == 'verify' else args.output)


parser = argparse.ArgumentParser(prog='rd05-release')
commands = parser.add_subparsers(dest='action', required=True)
for action in ('verify', 'sign'):
    command = commands.add_parser(action)
    command.add_argument('image', type=Path)
    command.add_argument('--public', required=True, type=Path)
    if action == 'verify':
        command.add_argument('--profile', type=Path)
    else:
        command.add_argument('--secret', required=True, type=Path)
        command.add_argument('--sha256', required=True)
        command.add_argument('--output', required=True, type=Path)
args = parser.parse_args()
os.umask(0o077)
try:
    with tempfile.TemporaryDirectory(prefix='rd05-release-') as tmp:
        release(args, Path(tmp))
except (OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired) as error:
    parser.exit(1, f'rd05-release: {error}\n')
