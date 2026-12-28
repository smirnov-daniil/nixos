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

    features.mesh.link = lib.mkIf tailscale.enable (lib.mkDefault {
      interface = tailscale.interfaceName;
      endpoint = config.networking.hostName;
      prefixes = [ipv4 ipv6];
      directIPv4Probe = "tailscale-ping";
      privateHttps = {
        name,
        port,
        url,
        unit,
      }: {
        description = "${name} HTTPS on the tailnet";
        wantedBy = ["multi-user.target"];
        wants = ["tailscaled.service" unit];
        after = ["tailscaled.service" unit];
        serviceConfig = {
          ExecStart = "${tailscale.package}/bin/tailscale serve --https=${toString port} ${url}";
          Restart = "always";
          RestartSec = 30;
        };
      };
    });
  };
}
