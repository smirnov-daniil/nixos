{
  pkgs,
  firmwarePublicKey ? null,
  chpasswd ? false,
  ed25519 ? false,
  extraPackages ? [],
}: let
  pins = import ./_pins.nix;
  feeds = import ./_feeds.nix {inherit pkgs;};
  input = name: pkgs.fetchurl (pins.files.${name} // {inherit name;});
in
  assert firmwarePublicKey == null || builtins.match "RW[Q-T][A-Za-z0-9+/]{53}" firmwarePublicKey != null;
    pkgs.runCommand "openwrt-rd05-source-${builtins.substring 0 8 pins.source}" {
      nativeBuildInputs = with pkgs; [gnupatch python3 gitMinimal];
    } ''
      mkdir "$out"
      cd "$out"
      tar --exclude="*/fullflash-templates" -xzf ${input "full.tar.gz"} --strip-components=1 --no-same-owner
      patch -p1 --batch --forward --fuzz=0 < ${input "rd05.patch"}
      mkdir "$TMPDIR/overlay"
      tar -xzf ${input "overlay.tar.gz"} --strip-components=1 --no-same-owner -C "$TMPDIR/overlay"
      (
        cd "$TMPDIR/overlay"
        find package scripts target -type f -print0 | sort -z | xargs -0 sha256sum > "$TMPDIR/files"
        test "$(wc -l < "$TMPDIR/files")" = 2903
        cp -R package scripts target "$out/"
      )
      sha256sum --quiet -c "$TMPDIR/files"
      ${pkgs.lib.optionalString chpasswd ''
        substituteInPlace package/utils/busybox/Config-defaults.in \
          --replace-fail $'config BUSYBOX_DEFAULT_CHPASSWD\n\tbool\n\tdefault n' $'config BUSYBOX_DEFAULT_CHPASSWD\n\tbool\n\tdefault y'
      ''}
      cp ${input "rd05.diffconfig"} .config
      chmod u+w .config
      printf '\nCONFIG_PACKAGE_ucert=y${pkgs.lib.optionalString ed25519 "\\nCONFIG_DROPBEAR_ED25519=y"}\n' >> .config${pkgs.lib.concatMapStrings (name: "\nprintf 'CONFIG_PACKAGE_${name}=y\\n' >> .config") extraPackages}
      (
        cd package/base-files/files
        ${pkgs.lib.optionalString (firmwarePublicKey != null) ''
        mkdir -p etc/rd05
        printf '%s\n' 'untrusted comment: RD05 firmware' '${firmwarePublicKey}' > etc/rd05/firmware.pub
      ''}
        sha256sum -c - <<'HASHES'
      f23a709e142752887e7982a9783a9f6861fb763c642d3cf3121200f06ad1c974  lib/upgrade/fwtool.sh
      3aa49b4fd448efd7ff19cfc91cc419488d32efec59efee5bf3da39367fe40c91  usr/libexec/validate_firmware_image
      227db731326313bd43553645523874f308a381f8593e20a03081f9cdfb1fca18  sbin/sysupgrade
      HASHES
        sed -n '/^fwtool_check_image()/,$p' lib/upgrade/fwtool.sh > "$TMPDIR/image-check"
        cat ${./firmware-signature.sh} "$TMPDIR/image-check" > lib/upgrade/fwtool.sh
        substituteInPlace usr/libexec/validate_firmware_image \
          --replace-fail '[ "$FWTOOL_SIGNATURE" -ne 0 ] && notify_firmware_invalid' '[ "$FWTOOL_SIGNATURE" -ne 0 ] && notify_firmware_broken'
        substituteInPlace sbin/sysupgrade --replace-fail 'json_get_var valid "valid"' \
          'json_get_var forceable "forceable"
      [ "$forceable" = 1 ] || { echo "Firmware validation failed" >&2; exit 1; }
      json_get_var valid "valid"'
      )
      cmp ${input "rd05.dts"} target/linux/realtek/dts/rtl8197f_xiaomi_r4-rd05.dts
      cmp ${input "rtl8197f.mk"} target/linux/realtek/image/rtl8197f.mk
      test ! -e fullflash-templates
      export SOURCE_DATE_EPOCH=1795911899
      printf '%s\n' "$SOURCE_DATE_EPOCH" > version.date
      mkdir vendor
      ${pkgs.lib.concatMapStringsSep "\n" (feed: ''
          cp -R ${feed.tree} vendor/${feed.name}
          printf '%s\n' 'src-cpy ${feed.name} vendor/${feed.name}' >> feeds.conf
          printf '%s\n' '${feed.name} ${feed.rev}' >> feeds.lock
        '')
        feeds}
      diff -u <(awk '/^src-git / {print $2}' feeds.conf.default) <(cut -d' ' -f2 feeds.conf)
      test -f vendor/luci/collections/luci/Makefile
      chmod u+w vendor/luci/luci.mk
      python3 -I ${./luci-version.py} vendor/luci/luci.mk "$TMPDIR/luci-fixed.mk"
      bash ${./repeat-inputs.sh} "$TMPDIR/luci-fixed.mk"
      ${pkgs.perl}/bin/perl scripts/feeds list -n > "$TMPDIR/feed-names"
      diff -u <(cut -d' ' -f1 feeds.lock) "$TMPDIR/feed-names"
    ''
