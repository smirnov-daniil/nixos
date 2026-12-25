{pkgs}: let
  home = import ./_home.nix;
  example = {
    wan = "dhcp";
    subnet = 45;
    dhcpStart = 50;
    dhcpLimit = 90;
    leaseHours = 8;
    country = "DE";
    wifi5 = {
      ssid = "RD05-test-5";
      channel = 40;
    };
    wifi2 = {
      ssid = "RD05-test-2";
      channel = 6;
    };
  };
  invalid = [
    {wan = "unknown";}
    {country = "00";}
    {wifi5 = example.wifi5 // {channel = 6;};}
    {wifi2 = example.wifi2 // {channel = 40;};}
    {wifi2 = example.wifi2 // {ssid = "invalid'\n";};}
    {wifi5 = example.wifi5 // {ssid = "123456789012345678901234567890123";};}
  ];
  files = home example;
in
  assert builtins.all (args: !(builtins.tryEval (builtins.deepSeq (home (example // args)) true)).success) invalid;
    pkgs.runCommand "rd05-home-example" {nativeBuildInputs = [pkgs.uci];} ''
      mkdir -p "$out/etc/config" state
      ${pkgs.lib.concatStringsSep "\n" (pkgs.lib.mapAttrsToList (name: body: ''
          cp ${pkgs.writeText name body} "$out/etc/config/${name}"
        '')
        files)}
      uci() { command uci -c "$out/etc/config" -t "$PWD/state" "$@"; }
      for name in network firewall dhcp wireless; do uci export "$name" >/dev/null; done
      test "$(uci get network.lan.ipaddr)" = 192.168.45.1
      test "$(uci get dhcp.lan.limit)" = 90
      for n in 0 1; do
        test "$(uci get wireless.radio$n.disabled)" = 1
        test "$(uci get wireless.default_radio$n.disabled)" = 1
        test "$(uci get wireless.default_radio$n.encryption)" = psk2+ccmp
        test "$(uci get wireless.default_radio$n.device)" = radio$n
        if uci -q get "wireless.default_radio$n.key" >/dev/null; then exit 1; fi
      done
    ''
