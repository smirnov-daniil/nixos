{
  lib,
  plan,
}: let
  ssid = "WiFi";
  base = import ./_home.nix {
    inherit (plan) subnet dhcpStart dhcpLimit leaseHours;
    wan = "dhcp";
    dropWan = true;
    country = "RU";
    wifi5 = {
      inherit ssid;
      channel = 36;
    };
    wifi2 = {
      inherit ssid;
      channel = 6;
    };
  };
  forward = port: ''
    config redirect 'tai_lung_tcp_${toString port}'
      option name 'Tai Lung TCP ${toString port}'
      option family 'ipv4'
      option src 'wan'
      option src_dport '${toString port}'
      option dest 'lan'
      option dest_ip '${plan.hosts.tai-lung.ip}'
      option dest_port '${toString port}'
      option proto 'tcp'
      option target 'DNAT'
      option reflection '0'
  '';
  reservations = lib.concatStringsSep "\n" (lib.mapAttrsToList (name: host: ''
      config host 'lease_${builtins.replaceStrings ["-"] ["_"] name}'
        option name '${name}'
        option mac '${host.mac}'
        option ip '${host.ip}'
        option dns '1'
        option broadcast '${
        if host.broadcast
        then "1"
        else "0"
      }'
    '')
    plan.hosts);
in
  base
  // {
    firewall = base.firewall + "\n" + lib.concatMapStringsSep "\n" forward [80 443];
    dhcp =
      base.dhcp
      + ''

        config domain 'router'
          option name '${plan.hostname}.lan'
          option ip '${plan.gateway}'

      ''
      + reservations;
  }
