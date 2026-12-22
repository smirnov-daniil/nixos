{
  inputs,
  self,
  ...
}: let
  inherit (import ../_lib.nix {inherit inputs;}) mkHost;
  node = self.nixosConfigurations.tai-lung;
  inherit (node) config;
  target = config.features.deploy-rs.server;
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

    deploy.nodes = inputs.nixpkgs.lib.optionalAttrs target.enable {
      tai-lung = {
        hostname = config.networking.hostName;
        sshUser = target.user;
        sshOpts = ["-p" "22" "-o" "BatchMode=yes" "-o" "PubkeyAuthentication=no" "-o" "ForwardAgent=no"];
        interactiveSudo = !target.passwordlessSudo;
        profiles.system = {
          user = "root";
          path = inputs.deploy-rs.lib.${node.pkgs.stdenv.hostPlatform.system}.activate.nixos node;
        };
      };
    };
  };
}
