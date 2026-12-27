{self, ...}: {
  flake.modules.nixos.mesh-tailscale = {
    config,
    lib,
    ...
  }: let
    inherit (config.services) tailscale;
    inherit (import ../../profiles/tailscale.nix) ipv4 ipv6;
  in {
    imports = [self.nixosModules.mesh];

    features.mesh.link = lib.mkIf tailscale.enable {
      interface = tailscale.interfaceName;
      endpoint = config.networking.hostName;
      prefixes = [ipv4 ipv6];
      directIPv4Probe = "tailscale-ping";
    };
  };
}
