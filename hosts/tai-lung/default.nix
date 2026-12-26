{
  inputs,
  self,
  ...
}: let
  inherit (import ../../nixos/hosts/_lib.nix {inherit inputs;}) mkHost;
  node = self.nixosConfigurations.tai-lung;
  inherit (node) config;
  target = config.features.deploy-rs.server;
  identity =
    if target.enable
    then "tai-lung-deploy"
    else "server";
  modules = [
    self.nixosModules.tai-lung-configuration
    self.nixosModules.tai-lung-hardware
  ];
in {
  flake = {
    nixosModules.tai-lung.imports = modules;
    nixosConfigurations.tai-lung = mkHost {
      modules = [self.nixosModules.tai-lung];
    };

    deploy.nodes = inputs.nixpkgs.lib.optionalAttrs config.services.openssh.enable {
      tai-lung = {
        hostname = config.networking.hostName;
        sshUser =
          if target.enable
          then target.user
          else config.preferences.user.name;
        sshOpts = [
          "-p"
          (toString config.sanctum.nginx.sshOverTls.sshPort)
          "-i"
          "~/.ssh/${identity}"
          "-o"
          "IdentitiesOnly=yes"
          "-o"
          "StrictHostKeyChecking=yes"
          "-o"
          "ForwardAgent=no"
        ];
        interactiveSudo = !target.enable;
        profiles.system = {
          user = "root";
          path = inputs.deploy-rs.lib.${node.pkgs.stdenv.hostPlatform.system}.activate.nixos node;
        };
      };
    };
  };
}
