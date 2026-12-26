import importlib.util
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys


assert os.getpid() == 2 and os.getuid() == 0
spec = importlib.util.spec_from_file_location('deploy', '/project/packages/rd05/slade/deploy.py')
deploy = importlib.util.module_from_spec(spec)
spec.loader.exec_module(deploy)
for path in ('/tmp/sysinfo', '/tmp/.uci', '/sys/class/net/wlan0', '/sys/class/net/wlan1', '/etc/config'):
    Path(path).mkdir(parents=True, exist_ok=True)
Path('/tmp/sysinfo/board_name').write_text('xiaomi,r4-rd05\n')
Path('/etc/passwd').write_text('root:x:0:0:root:/root:/bin/ash\n')
Path('/etc/group').write_text('root:x:0:\nshadow:x:42:\n')
shadow = Path('/etc/shadow')
shadow.write_text('root:!:19000:0:99999:7:::\n')
shadow.chmod(0o600)
wireless = Path('/etc/config/wireless')
for name in ('wireless', 'network', 'dhcp', 'firewall'):
    shutil.copyfile('/rom/etc/config/' + name, '/etc/config/' + name)
shutil.copytree('/rom/etc/dropbear', '/etc/dropbear')
Path('/etc/config/dropbear').write_text("config dropbear 'main'\n option PasswordAuth 'on'\n option Port '22'\n")
Path('/etc/config/system').write_text("config system\n option hostname 'slade'\n")
psk = " Slade ' $() \\ # ; `false` \" "
hashed = '$6$fixture$' + 'a' * 86
body = deploy.payload(psk, hashed)
for invalid in ('short', 'x' * 64, 'unsafe\nvalue', 'abc\x00defgh'):
    try:
        deploy.payload(invalid, hashed)
    except ValueError:
        continue
    raise AssertionError('unsafe PSK accepted')
try:
    deploy.payload(psk, 'not a crypt hash')
except ValueError:
    pass
else:
    raise AssertionError('invalid hash accepted')


def start(mode='apply', extra='', wired=True):
    gateway, script = deploy.receiver(Path('/rom'), mode)
    script = f'wired={int(wired)}\n' + script
    assert gateway == '192.168.31.1'
    mocks = '''
fw4() { echo "$1" >> /tmp/fw; }
wifi() { echo reload >> /tmp/reloads; }
ubus() { echo true; }
jsonfilter() { cat; }
'''
    script = script.replace('service_action() { "/etc/init.d/$1" "$2"; }', 'service_action() { echo "$1 $2" >> /tmp/dns; }')
    script = script.replace('/rom/usr/lib/opkg/info/$pkg.control', '/tmp/sysinfo/board_name')
    return subprocess.Popen(['ash', '-c', mocks + extra + '\n' + script], stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0)


def snapshot():
    return tuple(Path('/etc/config', name).read_bytes() for name in ('dhcp', 'firewall', 'wireless', 'dropbear')) + (shadow.read_bytes(),)


def reject(data, extra='', rollback=True, wired=True):
    previous = snapshot()
    with start(extra=extra, wired=wired) as proc:
        output = proc.communicate(data, timeout=12)[0]
        assert proc.returncode != 0 and b'CONFIRMED' not in output
        assert (b'ROLLED_BACK' in output) == rollback, output.splitlines()[-1:]
        assert psk.encode() not in output and hashed.encode() not in output
    assert snapshot() == previous and not Path('/tmp/slade-apply').exists()


for name in ('dhcp', 'firewall'):
    with Path('/etc/config', name).open('a') as f:
        f.write("\nconfig rule 'obsolete'\n")
initial = snapshot()
with start('check') as proc:
    deploy.transaction(proc, None)
assert snapshot() == initial
reject(body, 'fw4() { if [ "$1" = check ] && ! grep -q obsolete /etc/config/firewall; then return 1; fi; }')
reject(body, 'uci() { return 1; }', False)
reject(body, 'service_action() { if [ "$1 $2" = "dropbear reload" ] && [ "$(uci get dropbear.main.PasswordAuth)" = off ]; then return 1; fi; }')


def lost_connection():
    raise ConnectionError('reconnect failed')


with start() as proc:
    try:
        deploy.transaction(proc, lambda: body, lost_connection)
    except ConnectionError:
        pass
    else:
        raise AssertionError('missing SSH confirmation')
    proc.stdin.close()
    assert proc.wait(timeout=12) != 0
assert snapshot() == initial
reject(body, 'ubus() { echo false; }; sleep() { :; }')
reject(body)
reject(body + b'NO\n')
reject(body + b'CONFIRM\n', 'chpasswd() { return 1; }', False)
print('Preflight, radio failure, lost client, refusal and password failure OK', flush=True)
with start() as proc:
    deploy.transaction(proc, lambda: body)
for i in ('0', '1'):
    for key, expected in [(f'default_radio{i}.key', psk), (f'default_radio{i}.disabled', '0'), (f'radio{i}.disabled', '0')]:
        assert subprocess.check_output(['uci', 'get', 'wireless.' + key]).decode() == expected + '\n'
assert shadow.read_text().split(':')[1] == hashed
assert wireless.stat().st_mode & 0o077 == 0
for name in ('dhcp', 'firewall'):
    assert Path('/etc/config', name).read_bytes() == Path('/rom/etc/config', name).read_bytes()
for field in ('PasswordAuth', 'RootPasswordAuth'):
    assert subprocess.check_output(['uci', 'get', 'dropbear.main.' + field]).strip() == b'off'
assert subprocess.check_output(['uci', 'get', 'dropbear.main.Port']).strip() == b'22'
applied = snapshot()
fw = Path('/tmp/fw').read_bytes()
dns = Path('/tmp/dns').read_text().count('restart')
with start(extra='wifi() { exit 1; }; chpasswd() { exit 1; }') as proc:
    deploy.transaction(proc, lambda: body)
assert snapshot() == applied
assert Path('/tmp/fw').read_bytes() == fw and Path('/tmp/dns').read_text().count('restart') == dns
reject(deploy.payload('another fixture', hashed))
assert snapshot() == applied
with Path('/etc/config/firewall').open('a') as f:
    f.write("\nconfig rule 'obsolete'\n")
fw = Path('/tmp/fw').read_bytes()
reloads = Path('/tmp/reloads').read_bytes()
reject(deploy.payload('another fixture', hashed), rollback=False, wired=False)
wireless.write_bytes(re.sub(rb"option ssid [^\n]*", b"option ssid 'ChangedSSID'", applied[2], count=1))
assert wireless.read_bytes() != applied[2]
reject(body, rollback=False, wired=False)
assert Path('/tmp/fw').read_bytes() == fw
wireless.write_bytes(applied[2])
with start(wired=False) as proc:
    deploy.transaction(proc, lambda: body)
assert snapshot() == applied
assert Path('/tmp/fw').read_bytes() != fw
assert Path('/tmp/reloads').read_bytes() == reloads
print('Wi-Fi: firewall applied; PSK and SSID changes refused before any reload')
print('Dual-band credentials, Dropbear rollback, reconnect failure, unchanged repeat and rotation OK')
