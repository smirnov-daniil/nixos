{
  pkgs,
  source,
  chpasswd ? false,
}: let
  digest =
    if chpasswd
    then "d5ced88ba6b330dc8380e437a1208d418fdee63900204983c1929bbe3787b4ed"
    else "6f11d70e27dc70e7b561683565680b4e0588e8cd4b3a48bf34aaa370e727f4c2";
in
  pkgs.runCommandCC "rd05-defconfig" {
    nativeBuildInputs = with pkgs; [bison flex python3 perl file which wget gitMinimal rsync unzip util-linux];
    buildInputs = with pkgs; [ncurses zlib];
  } ''
    export HOME=$TMPDIR LC_ALL=C TERM=dumb
    cp -R ${source} tree
    chmod -R u+w tree
    cd tree
    substituteInPlace rules.mk --replace-fail /usr/bin/env "$(command -v env)"
    patchShebangs --build scripts > "$TMPDIR/shebangs" 2>&1
    run() {
      "$@" > "$TMPDIR/$1.log" 2>&1 || { tr '\r' '\n' < "$TMPDIR/$1.log" | tail -30; exit 1; }
    }
    export SOURCE_DATE_EPOCH
    SOURCE_DATE_EPOCH=$(cat version.date)
    run perl scripts/feeds update -a
    cmp vendor/luci/luci.mk feeds/luci/luci.mk
    run perl scripts/feeds install luci liblzma libnetsnmp libev libpam libtirpc
    run make -j2 defconfig
    if grep -Ei 'error:|recursive dependency|WARNING: Makefile|not found|failed to' "$TMPDIR/make.log"; then exit 1; fi
    for feed in packages luci routing telephony; do test -s "feeds/$feed.index"; done
    for symbol in SIGNED_PACKAGES SIGNATURE_CHECK PACKAGE_openwrt-keyring PACKAGE_usign PACKAGE_ucert TARGET_realtek_rtl8197f_DEVICE_xiaomi_r4_rd05 PACKAGE_dnsmasq PACKAGE_firewall4 PACKAGE_luci PACKAGE_rtl8367d-compat PACKAGE_kmod-rtl8192cd-rtl8197f-rd05 PACKAGE_rtl8197f-rd05-base; do
      grep -Fx "CONFIG_$symbol=y" .config
    done
    echo '${digest}  .config' | sha256sum -c -
    cp .config "$out"
  ''
