from pathlib import Path
import re
import struct
import subprocess

base = Path('/work/tree')
target = base / 'build_dir/target-mipsel_24kc_musl'
build = target / 'linux-realtek_rtl8197f'
kernel = build / 'linux-6.6.114'
out = base / 'bin/targets/realtek/rtl8197f'
name = 'openwrt-realtek-rtl8197f-xiaomi_r4_rd05'
image = out / (name + '-squashfs-rootfs.bin')
release = (kernel / 'include/config/kernel.release').read_text().strip()
abi = (kernel / '.vermagic').read_text().strip()
manifest = (out / (name + '.manifest')).read_text().splitlines()
assert release == '6.6.114' and re.fullmatch('[a-f0-9]{32}', abi)
assert f'kernel - {release}~{abi}-r1' in manifest
assert any(s.startswith('kmod-rtl8192cd-rtl8197f-rd05 - ' + release + '-') for s in manifest)
config = (kernel / '.config').read_text().splitlines()
for key in ['RTL8197F_RTKNET', 'RTL8197F_RD05_OEM_SWITCH_PREINIT', 'PCIE_RTL8197F', 'PCI']:
    assert f'CONFIG_{key}=y' in config, key


def unpack(*args):
    return subprocess.check_output([base / 'staging_dir/host/bin/unsquashfs4', '-processors', '1', *args[:1], image, *args[1:]], timeout=20)


files = unpack('-ls').decode().splitlines()
mods = [s.removeprefix('squashfs-root/') for s in files if s.endswith('.ko')]
assert len(mods) == 56 and f'lib/modules/{release}/rtl8192cd.ko' in mods
assert b'option check_signature' in unpack('-cat', 'etc/opkg.conf').splitlines()
keys = {s for s in files if s.startswith('squashfs-root/etc/opkg/keys/')}
assert keys == {'squashfs-root/etc/opkg/keys/d310c6f2833e97f7'}
assert 'squashfs-root/usr/bin/ucert' in files
assert any(s.startswith('ucert - ') for s in manifest)
for script in ['lib/upgrade/fwtool.sh', 'usr/libexec/validate_firmware_image', 'sbin/sysupgrade']:
    assert unpack('-cat', script) == (base / 'package/base-files/files' / script).read_bytes(), script
key = 'etc/rd05/firmware.pub'
expected = base / 'package/base-files/files' / key
assert ('squashfs-root/' + key in files) == expected.exists()
if expected.exists():
    assert unpack('-cat', key) == expected.read_bytes()
print('RD05 firmware signature policy and ucert present; key provisioned:', expected.exists())
magic = set()
for path in mods:
    assert path.startswith(f'lib/modules/{release}/')
    data = unpack('-cat', path)
    assert data == (target / 'root-realtek' / path).read_bytes(), path
    assert data[:6] == b'\x7fELF\x01\x01' and struct.unpack_from('<HH', data, 16) == (1, 8), path
    assert struct.unpack_from('<I', data, 36)[0] >> 28 == 7, path
    tags = re.findall(rb'\x00vermagic=([^\x00]+)', data)
    assert len(tags) == 1 and tags[0].startswith(release.encode() + b' '), path
    magic.add(tags[0])
assert len(magic) == 1, magic
assert next(iter(magic)) + b'\0' in (build / 'vmlinux.debug').read_bytes()
assert 'CONFIG_MODULE_STRIPPED=y' in config
print('CONFIG_MODULE_STRIPPED=y: runtime vermagic check disabled')
print(len(mods), 'MIPS32r2 LE modules, including rtl8192cd, vermagic', magic.pop().decode(), 'OpenWrt ABI', abi)
if Path('/tmp/lab').is_dir():
    overlay = Path('/tmp/lab')
    if (overlay / 'etc/uci-defaults/zz-slade').exists():
        assert any(p.endswith('/chpasswd') for p in files)
        assert 'CONFIG_DROPBEAR_ED25519=y' in (base / '.config').read_text().splitlines()
        assert b'ssh-ed25519' in unpack('-cat', 'usr/sbin/dropbear')
        assert (overlay / 'etc/dropbear/authorized_keys').read_bytes().startswith(b'ssh-ed25519 ')
    for path in sorted(str(p.relative_to(overlay)) for p in overlay.rglob('*') if p.is_file()):
        assert unpack('-cat', path) == (Path('/tmp/lab') / path).read_bytes(), path
        print('SquashFS matches overlay:', path)
