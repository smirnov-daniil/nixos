{
  pkgs,
  downloads,
  lab,
  homeExample,
  homeLan,
}: let
  archive = name: (pkgs.lib.findSingle (f: pkgs.lib.hasPrefix "${name}-" f.name) null null downloads.archives).path;
  fw4 =
    pkgs.runCommandCC "rd05-firewall4-test" {
      buildInputs = [pkgs.ucode pkgs.uci pkgs.json_c];
    } ''
      mkdir -p "$out"
      ${pkgs.zstd}/bin/zstd -dc ${archive "firewall4"} | tar xf - --strip-components=2 -C "$out" --wildcards '*/root/usr/share/*'
      ${pkgs.zstd}/bin/zstd -dc ${archive "ucode"} | tar xf - --strip-components=2 --wildcards '*/lib/uci.c'
      cc -O2 -shared -fPIC uci.c -luci -lucode -o "$out/usr/share/ucode/uci.so"
      cp ${./net-ubus.uc} "$out/usr/share/ucode/ubus.uc"
    '';
  path = pkgs.lib.makeBinPath [pkgs.iproute2 pkgs.nftables pkgs.dnsmasq pkgs.uci pkgs.ucode pkgs.python3];
in
  pkgs.writeShellScriptBin "rd05-net-test" ''
    set -eu
    for profile in ${lab} ${homeExample} ${homeLan}; do
      ${pkgs.bubblewrap}/bin/bwrap --unshare-all --die-with-parent --new-session --clearenv \
      --uid 0 --gid 0 --cap-add CAP_NET_ADMIN --cap-add CAP_NET_RAW --cap-add CAP_NET_BIND_SERVICE --cap-add CAP_SYS_ADMIN \
      --setenv PATH ${path} --ro-bind /nix/store /nix/store --proc /proc --dev /dev --tmpfs /tmp \
      --ro-bind ${pkgs.bash}/bin/bash /bin/sh --ro-bind ${pkgs.nftables}/bin/nft /usr/sbin/nft --ro-bind ${fw4}/usr/share /usr/share --ro-bind "$profile/etc/config" /etc/config \
      --chdir /tmp ${pkgs.python3}/bin/python3 -I ${./net-test.py} "$profile"
    done
  ''
