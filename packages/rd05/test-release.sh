set -euo pipefail
umask 077
reject() {
  if "$@" >/dev/null 2>&1; then
    echo 'Unexpected release acceptance' >&2
    exit 1
  fi
}
mkdir -p root/etc/{rd05,config,dropbear,uci-defaults}
for item in config/{network,dhcp,wireless,firewall} dropbear/authorized_keys uci-defaults/{zz-rd05-lab,zz-slade}; do
  printf '%s\n' "$item" > "root/etc/$item"
done
usign -G -s signer -p trusted.pub
usign -G -s other -p other.pub
cp trusted.pub root/etc/rd05/firmware.pub
mksquashfs root fs -noappend -processors 1 -no-progress >/dev/null
printf 'cs6c\x80\xcf\0\0\0\x06\0\0' > build.bin
truncate -s 3080192 build.bin
cat fs >> build.bin
printf '%s\n' '{"supported_devices":["xiaomi,r4-rd05"],"version":{"board":"xiaomi_r4_rd05","target":"realtek/rtl8197f"}}' > meta
cp build.bin wrong-board.bin
sed 's/xiaomi_r4_rd05/other/g' meta > wrong-meta
fwtool -I wrong-meta wrong-board.bin
fwtool -I meta build.bin
cp build.bin payload
usign -S -m build.bin -s other -x build.sig
fwtool -S build.sig build.bin
fwtool -S build.sig wrong-board.bin
reject rd05-release sign wrong-board.bin --output release.bin --public trusted.pub --secret signer --sha256 "$(sha256sum wrong-board.bin | cut -d' ' -f1)"
hash=$(sha256sum build.bin | cut -d' ' -f1)
sign=(rd05-release sign build.bin --output release.bin)
reject "${sign[@]}" --public trusted.pub --secret signer --sha256 wrong
reject "${sign[@]}" --public other.pub --secret other --sha256 "$hash"
reject "${sign[@]}" --public trusted.pub --secret other --sha256 "$hash"
chmod 644 signer
reject "${sign[@]}" --public trusted.pub --secret signer --sha256 "$hash"
chmod 600 signer
[[ ! -e release.bin ]]
"${sign[@]}" --public trusted.pub --secret signer --sha256 "$hash"
reject "${sign[@]}" --public trusted.pub --secret signer --sha256 "$hash"
rd05-release verify release.bin --public trusted.pub
rd05-release verify release.bin --public trusted.pub --profile root
printf 'changed\n' >> root/etc/config/firewall
reject rd05-release verify release.bin --public trusted.pub --profile root
reject rd05-release verify release.bin --public other.pub
reject rd05-release verify payload --public trusted.pub
fwtool -T -s /dev/null release.bin | cmp - payload
cp release.bin changed.bin
printf X | dd of=changed.bin bs=1 seek=100 conv=notrunc status=none
reject rd05-release verify changed.bin --public trusted.pub
printf '%s  build.bin\n' "$hash" | sha256sum -c -
