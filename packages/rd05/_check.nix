{
  pkgs,
  profile,
  lab,
}: let
  invalid = [
    {subnet = 256;}
    {subnet = "31";}
    {dhcpStart = 1;}
    {
      dhcpStart = 254;
      dhcpLimit = 2;
    }
    {dhcpLimit = 0;}
    {leaseHours = -1;}
  ];
  last = profile {
    subnet = 42;
    dhcpStart = 254;
    dhcpLimit = 1;
  };
in
  assert builtins.all (args: !(builtins.tryEval (profile args)).success) invalid;
  assert pkgs.lib.hasInfix "192.168.42.1" last.network;
    pkgs.runCommand "rd05-lab-check" {nativeBuildInputs = [pkgs.uci];} ''
      cp -R ${lab}/etc/config config
      chmod -R u+w config
      mkdir state
      uci() { command uci -c "$PWD/config" -t "$PWD/state" "$@"; }
      get() { uci get "$1"; }
      for file in network firewall dhcp wireless; do
        uci export "$file" > "$TMPDIR/$file.export"
      done
      test "$(get network.lan.ipaddr)" = 192.168.31.1
      test "$(get network.lan.device)" = "$(get network.br_lan.name)"
      test "$(get network.br_lan.ports)" = eth1
      test "$(get network.wan.device)" = eth2
      test "$(get network.wan.proto)" = dhcp
      test "$(get dhcp.wan.ignore)" = 1
      test "$(get dhcp.resolver.localservice)" = 1
      test "$(get dhcp.lan.start)" = 100
      test "$(get dhcp.lan.limit)" = 150
      test "$(get firewall.outside.network)" = wan
      test "$(get firewall.outside.input)" = REJECT
      test "$(get firewall.outside.forward)" = REJECT
      test "$(get firewall.outside.masq)" = 1
      test "$(get firewall.internet.src)" = lan
      test "$(get firewall.internet.dest)" = wan
      test "$(get firewall.renew.src)" = wan
      test "$(get firewall.renew.proto)" = udp
      test "$(get firewall.renew.dest_port)" = 68
      test "$(grep -c '^config ' "$TMPDIR/firewall.export")" = 5
      test "$(get wireless.radio0.disabled)" = 1
      test "$(get wireless.radio1.disabled)" = 1
      test "$(grep -c '^config ' "$TMPDIR/wireless.export")" = 2
      sed 's@/tmp/sysinfo/board_name@board_name@g' ${lab}/etc/uci-defaults/zz-rd05-lab > defaults
      uci set network.lan.ipaddr=192.168.1.1
      uci set network.br_lan.macaddr=02:00:00:00:00:01
      uci set network.wan.macaddr=02:00:00:00:00:02
      uci set network.wan6=interface
      uci set network.lan.ip6assign=60
      uci set dhcp.lan.limit=25
      uci add_list dhcp.resolver.rebind_domain=dns.msftncsi.com
      uci commit
      echo other > board_name
      if (source ./defaults); then exit 1; fi
      test -z "$(uci changes)"
      echo xiaomi,r4-rd05 > board_name
      for pass in 1 2; do
        (source ./defaults)
        uci commit
        test "$(get network.lan.ipaddr)" = 192.168.31.1
        test "$(get network.br_lan.macaddr)" = 02:00:00:00:00:01
        test "$(get network.wan.macaddr)" = 02:00:00:00:00:02
        test "$(get dhcp.lan.limit)" = 150
        for key in network.lan.ip6assign network.wan6 dhcp.resolver.rebind_domain; do
          if uci -q get "$key"; then exit 1; fi
        done
      done
      touch "$out"
    ''
