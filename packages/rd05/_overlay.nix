{
  pkgs,
  hostname ? null,
  authorizedKey ? null,
}: files:
assert (hostname == null) == (authorizedKey == null);
  pkgs.runCommand "rd05-lab" {nativeBuildInputs = [pkgs.uci];} ''
    config="$out/etc/config"
    defaults="$out/etc/uci-defaults/zz-rd05-lab"
    mkdir -p "$config" "$(dirname "$defaults")" state
    ${pkgs.lib.concatStringsSep "\n" (
      pkgs.lib.mapAttrsToList (name: body: ''
        cp ${pkgs.writeText name body} "$config/${name}"
        uci -c "$config" -t "$PWD/state" export ${name} >/dev/null
      '')
      files
    )}
    cat > "$defaults" <<'EOF'
    [ "$(cat /tmp/sysinfo/board_name)" = xiaomi,r4-rd05 ] || exit 1
    [ "$(uci -q get network.br_lan.ports)" = eth1 ] || exit 1
    [ "$(uci -q get network.wan.device)" = eth2 ] || exit 1
    EOF
    for key in network.lan.ipaddr network.lan.netmask dhcp.lan.start dhcp.lan.limit dhcp.lan.leasetime dhcp.lan.dhcpv4; do
      value=$(uci -c "$config" -t "$PWD/state" get "$key")
      printf "uci set '%s=%s' || exit 1\n" "$key" "$value" >> "$defaults"
    done
    cat >> "$defaults" <<'EOF'
    for key in network.lan.ip6assign network.wan6 network.globals.ula_prefix dhcp.resolver.rebind_domain; do
      if uci -q get "$key" >/dev/null; then
        uci delete "$key" || exit 1
      fi
    done
    exit 0
    EOF
    ${pkgs.lib.optionalString (hostname != null) ''
      mkdir -p "$out/etc/dropbear"
      cp ${pkgs.writeText "admin.pub" (authorizedKey + "\n")} "$out/etc/dropbear/authorized_keys"
      ${pkgs.openssh}/bin/ssh-keygen -lf "$out/etc/dropbear/authorized_keys" >/dev/null
      printf '%s\n' "uci set 'system.@system[0].hostname=${hostname}' || exit 1" > "$out/etc/uci-defaults/zz-slade"
    ''}
    sh -n "$defaults"
  ''
