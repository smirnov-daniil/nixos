import hashlib
import lzma
from pathlib import Path
import struct
import zlib


def require(ok, label):
    if not ok:
        raise ValueError(label)


base = Path('work/tree')
out = base / 'bin/targets/realtek/rtl8197f'
build = base / 'build_dir/target-mipsel_24kc_musl/linux-realtek_rtl8197f'
prefix = 'openwrt-realtek-rtl8197f-xiaomi_r4_rd05-'
images = {}
for kind in ['squashfs-kernel-cs6c', 'squashfs-rootfs', 'squashfs-sysupgrade', 'initramfs-kernel']:
    data = (out / (prefix + kind + '.bin')).read_bytes()
    print(kind, len(data), hashlib.sha256(data).hexdigest())
    images[kind] = data
k, r, s, u = images.values()
magic, load, start, length = struct.unpack_from('>4sIII', k)
require((magic, load, start) == (b'cs6c', 0x80cf0000, 0x60000), 'kernel header')
require(0 < length <= len(k) - 16 and start + len(k) <= 0x350000, 'kernel size')
used = struct.unpack_from('<Q', r, 40)[0]
require(r[:4] == b'hsqs' and 96 <= used <= len(r) <= 0x530000, 'rootfs')
require(s.startswith(k) and s[0x2f0000:0x2f0000+used] == r[:used], 'sysupgrade content')
require(len(s) <= 14336 * 1024 and b'"xiaomi,r4-rd05"' in s[-2048:], 'metadata')
print('SquashFS used', used, 'free before padding', 0x530000 - used)
magic, crc, epoch, size, addr, entry, payload_crc, flags = struct.unpack_from('>8I', u)
require((magic, size, flags) == (0x27051956, len(u)-64, 0x05050203), 'uImage')
require(zlib.crc32(u[:4]+bytes(4)+u[8:64]) == crc and zlib.crc32(u[64:]) == payload_crc, 'uImage CRC')
dec = lzma.LZMADecompressor(format=lzma.FORMAT_ALONE, memlimit=128 << 20)
raw = dec.decompress(u[64:], max_length=64 << 20)
dtb = (build / 'image-rtl8197f_xiaomi_r4-rd05.dtb').read_bytes()
require(dtb.startswith(b'\xd0\x0d\xfe\xed') and b'xiaomi,r4-rd05\0' in dtb, 'RD05 DTB')
require(dec.eof and not dec.unused_data and raw == (build / 'vmlinux-initramfs').read_bytes() + dtb, 'initramfs payload')
print('uImage', hex(addr), hex(entry), len(raw), 'first words', raw[:16].hex())
for suffix in ['', '-initramfs']:
    elf = (build / ('vmlinux' + suffix + '.elf')).read_bytes()
    require(elf[:6] == b'\x7fELF\x01\x01' and struct.unpack_from('<H', elf, 18)[0] == 8, 'ELF32 MIPS LE')
    ep, off = struct.unpack_from('<II', elf, 24)
    stride, count = struct.unpack_from('<HH', elf, 42)
    loads = [struct.unpack_from('<8I', elf, off+i*stride) for i in range(count)]
    end = max(p[3]+p[5] for p in loads if p[0] == 1)
    print('ELF'+suffix, hex(ep), 'LOAD end', hex(end))
    if not suffix:
        require(end < load, 'flash loader overlap')
    elif entry != ep:
        require(entry == addr, 'uImage start')
        jump, delay = struct.unpack_from('<II', raw)
        dest = ((entry + 4) & 0xf0000000) | ((jump & 0x03ffffff) << 2)
        require(jump >> 26 == 2 and delay == 0 and dest == ep, 'MIPS entry trampoline')
        print('uImage J + NOP -> ELF entry', hex(dest))
