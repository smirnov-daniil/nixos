{
  pkgs,
  host,
}: let
  inherit (pkgs) lib;
  inherit (host) plan profile;
  files = {inherit (profile) network firewall dhcp;};
  fixture = {
    hostname = "router";
    subnet = 31;
    dhcpStart = 6;
    dhcpLimit = 249;
    leaseHours = 12;
    spare = 5;
    hosts.a = {
      address = 2;
      mac = "02:00:00:00:00:aa";
    };
  };
  mkPlan = import ../../hosts/_lan-plan.nix {inherit lib;};
  invalid = [
    {address = 1;}
    {address = 2;}
    {address = 5;}
    {address = 6;}
    {address = 254;}
    {address = 255;}
    {mac = "02:00:00:00:00:AA";}
    {mac = "01:00:00:00:00:22";}
    {mac = "not-a-mac";}
  ];
  attempt = changes:
    mkPlan (lib.recursiveUpdate fixture {
      hosts.b =
        {
          address = 3;
          mac = "02:00:00:00:00:bb";
        }
        // changes;
    });
in
  assert builtins.deepSeq (attempt {}) true;
  assert lib.all (changes: !(builtins.tryEval (builtins.deepSeq (attempt changes) true)).success) invalid;
    pkgs.runCommand "rd05-home-lan" {nativeBuildInputs = [pkgs.uci];} ''
      mkdir -p "$out/etc/config" state
      cp ${host.config.firmware.publicKey} "$out/firmware.pub"
      cp ${pkgs.writeText "settings.json" (builtins.toJSON {
        inherit (host.config.features.ssh) passwordAuthentication;
        inherit (host.config.features.wifi) passwordSecret;
        inherit (host.config.firmware) packages;
      })} "$out/settings.json"
      cp ${pkgs.writeText "lan.json" (builtins.toJSON plan)} "$out/lan.json"
      ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: body: ''
          cp ${pkgs.writeText name body} "$out/etc/config/${name}"
          uci -c "$out/etc/config" -t "$PWD/state" export ${name} >/dev/null
        '')
        files)}
    ''
