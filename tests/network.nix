{
  inputs,
  self,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: let
    wireguard = interfaces: config:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.wireguard
          {
            boot.isContainer = true;
            system.stateVersion = "25.11";
            sops.defaultSopsFile = ../hosts/gru/secrets/secrets.yaml;
            sops.age.keyFile = "/tmp/test-age-key";
            features.wireguard = {inherit interfaces;};
          }
          config
        ];
      }).config;
    shared.envSecret = "wireguard/wg0-env";
    sample = {
      vpn-1 = shared;
      "vpn.2" = shared;
    };
    cfg = wireguard sample {};
    profiles = cfg.networking.networkmanager.ensureProfiles;
    invalid = definitions: overrides: let
      c = wireguard definitions overrides;
    in
      lib.any (check: !check.assertion && lib.hasInfix "wireguard" (lib.toLower check.message)) c.assertions;
    validate = pkgs.writeShellScript "validate-wireguard" cfg.systemd.services.NetworkManager-ensure-profiles.preStart;
    keys = map (s: "VPN_1_${s}") ["PRIVATE_KEY" "MTU" "DNS" "ADDRESS" "PEER_PUBLIC_KEY" "PEER_ENDPOINT" "PEER_ALLOWED_IPS" "PEER_KEEPALIVE"];
  in {
    checks.nixos-enabled-wireguard = assert cfg.networking.networkmanager.enable;
    assert profiles.profiles.vpn-1.wireguard.private-key == "$VPN_1_PRIVATE_KEY";
    assert profiles.profiles."vpn.2".ipv4.address1 == "$VPN_2_ADDRESS";
    assert profiles.environmentFiles == [cfg.sops.secrets.${shared.envSecret}.path];
    assert invalid (sample // {"VPN.1" = shared;}) {};
    assert invalid (sample // {vpn3 = shared // {id = "vpn-1";};}) {};
    assert invalid {"bad/interface" = shared;} {};
    assert invalid sample {networking.networkmanager.enable = false;};
      builtins.seq cfg.system.build.toplevel.drvPath (
        pkgs.runCommand "nixos-enabled-wireguard" {} ''
          for first in ${lib.concatStringsSep " " keys}; do
            export "$first=sample" "''${first/1/2}=sample"
          done
          ${validate}
          unset VPN_2_PEER_ENDPOINT
          if ${validate} 2>error; then exit 1; fi
          [[ $(<error) = *VPN_2_PEER_ENDPOINT* ]]
          touch "$out"
        ''
      );
  };
}
