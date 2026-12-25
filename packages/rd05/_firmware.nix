{
  pkgs,
  env,
  source,
  downloads,
  config,
  lab,
  mode ? "prepare",
}: let
  checks = pkgs.linkFarm "rd05-build-checks" {
    inherit config;
    "requests.list" = ./requests.list;
    "modules.py" = ./modules.py;
    "check-signature.sh" = ./check-signature.sh;
    "verify-build.py" = ./verify-build.py;
    "build.sh" = ./firmware-stage.sh;
  };
in
  assert builtins.elem mode ["prepare" "world"];
    pkgs.runCommand "rd05-${mode}" {} ''
      set -eo pipefail
      ${pkgs.lib.optionalString (mode == "world") ''
        test "$(df -Pk . | awk 'END {print $4}')" -gt 62914560 || { echo 'RD05 needs 60 GiB free in the build directory' >&2; exit 1; }
      ''}
      mkdir work
      cp -rL ${downloads} dl
      cp -rL ${checks} checks
      ${pkgs.bubblewrap}/bin/bwrap --unshare-all --die-with-parent --new-session --clearenv \
        --uid 1000 --gid 100 --hostname rd05 --setenv PATH /usr/bin:/bin \
        --setenv HOME /work/home --setenv USER build --setenv LOGNAME build --setenv TZ UTC \
        --setenv NIX_BUILD_CORES "$NIX_BUILD_CORES" \
        --setenv LC_ALL C --setenv TERM dumb --setenv SOURCE_DATE_EPOCH "$(cat ${source}/version.date)" \
        --ro-bind ${env} / --proc /proc --dev /dev --tmpfs /tmp \
        --ro-bind ${source} /source --ro-bind "$PWD/dl" /dl --ro-bind ${lab} /tmp/lab \
        --ro-bind "$PWD/checks" /tmp/check --bind "$PWD/work" /work --chdir /work \
        /bin/bash /tmp/check/build.sh ${mode}
      ${
        if mode == "prepare"
        then ''
          cp work/ready "$out"
        ''
        else ''
          mkdir "$out"
          cd work/tree/bin/targets/realtek/rtl8197f
          for f in openwrt-realtek-rtl8197f-xiaomi_r4_rd05-{squashfs-sysupgrade,initramfs-kernel}.bin openwrt-realtek-rtl8197f-xiaomi_r4_rd05.manifest; do
            test -f "$f" && test ! -L "$f" || exit 1
            cp "$f" "$out/"
          done
          cd "$out"
          sha256sum *.bin *.manifest > sha256sums
        ''
      }
    ''
