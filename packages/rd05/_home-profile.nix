{
  lib,
  plan,
}: let
  ssid = "WiFi";
  base = import ./_home.nix {
    inherit (plan) subnet dhcpStart dhcpLimit leaseHours;
    wan = "dhcp";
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
    dhcp =
      base.dhcp
      + ''

        config domain 'router'
          option name '${plan.hostname}.lan'
          option ip '${plan.gateway}'

      ''
      + reservations;
  }
