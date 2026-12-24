{pkgs}: let
  pins = import ./_pins.nix;
  feeds = import ./_feeds.nix {inherit pkgs;};
  input = name: pkgs.fetchurl (pins.files.${name} // {inherit name;});
in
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
    cp ${input "rd05.diffconfig"} .config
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
