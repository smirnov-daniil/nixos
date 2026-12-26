{
  lib,
  plan,
  config,
}: let
  inherit (config.features) wifi firewall;
  inherit (config.features.dns) domain;
  base = import ./_home.nix {
    inherit (plan) subnet dhcpStart dhcpLimit leaseHours;
    inherit domain;
    inherit (config.networking) wan;
    dropWan = firewall.wanPolicy == "DROP";
    inherit (wifi) country;
    wifi5 = {
      inherit (wifi) ssid;
      channel = wifi.channel5g;
    };
    wifi2 = {
      inherit (wifi) ssid;
      channel = wifi.channel2g;
    };
  };
  forward = name: port: let
    label = lib.concatMapStringsSep " " (word: lib.toUpper (builtins.substring 0 1 word) + builtins.substring 1 (-1) word) (lib.splitString "-" name);
  in ''
    config redirect '${lib.replaceStrings ["-"] ["_"] name}_tcp_${toString port}'
      option name '${label} TCP ${toString port}'
      option family 'ipv4'
      option src 'wan'
      option src_dport '${toString port}'
      option dest 'lan'
      option dest_ip '${plan.hosts.${name}.ip}'
      option dest_port '${toString port}'
      option proto 'tcp'
      option target 'DNAT'
      option reflection '0'
  '';
  overrides = lib.concatStringsSep "\n" (lib.mapAttrsToList (fqdn: host: ''
      config domain
        option name '${fqdn}'
        option ip '${plan.hosts.${host}.ip}'
    '')
    config.features.dns.overrides);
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
    firewall = base.firewall + "\n" + lib.concatStringsSep "\n" (lib.concatLists (lib.mapAttrsToList (name: rule: map (forward name) rule.tcp) firewall.forwards));
    dhcp =
      base.dhcp
      + ''

        config domain 'router'
          option name '${plan.hostname}.${domain}'
          option ip '${plan.gateway}'

      ''
      + reservations
      + lib.optionalString (overrides != "") ("\n" + overrides);
  }
