{
  lib,
  inputs,
  self,
}: let
  configure = import ../nixos/hosts/gru/_configuration.nix {inherit lib inputs self;};
  evaluate = host:
    inputs.nixpkgs.lib.nixosSystem {
      system = self.nixosConfigurations.gru.pkgs.stdenv.hostPlatform.system;
      modules = [
        self.nixosModules.gru-hardware
        (configure {inherit host;})
      ];
    };
  minimal = {
    platform = "nixos";
    profiles = ["system" "personal"];
    modules = ["desktop" "intel"];
    sessions = ["umbriel"];
    roles = {
      terminal = "foot";
      browser = null;
      notifications = "mako";
      mesh = null;
      bypass = null;
    };
    local.polkitExec = false;
  };
  fixture =
    minimal
    // {
      modules = minimal.modules ++ ["display-mirror" "solaar" "wireguard" "deploy-rs-initiator"];
      settings.features.solaar.enable = true;
      local =
        minimal.local
        // {
          solaar = {
            keyboard = "01234567";
            mouse = "12345678";
            from = 0;
            to = 1;
          };
        };
    };
in {
  inherit configure evaluate fixture minimal;
  data = import ../hosts/gru;
  variant = overrides: evaluate (lib.recursiveUpdate fixture overrides);
}
