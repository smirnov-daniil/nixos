{
  self,
  lib,
  ...
}: let
  evaluate = host:
    self.nixosConfigurations.gru.extendModules {
      modules = [
        {
          disabledModules = [../hosts/gru/default.nix];
          config = host;
        }
        ({pkgs, ...}: {
          desktop.panel.provider = lib.mkOverride 60 (import ../packages/_quickshell-panel.nix {
            inherit pkgs;
            shell = self.packages.${pkgs.stdenv.hostPlatform.system}.quickshellWrapped;
          });
          desktop.notifications.external = lib.mkOverride 60 null;
        })
      ];
    };
  minimal = {
    profiles.system.enable = true;
    profiles.personal.enable = true;
    desktop.ghostty.primary = true;
    desktop.enable = true;
    programs.umbriel.enable = true;
  };
  fixture = lib.recursiveUpdate minimal {
    programs.solaar.enable = true;
    features.solaar.switch = {
      keyboard = "01234567";
      mouse = "12345678";
      from = 0;
      to = 1;
    };
  };
in {
  inherit evaluate fixture minimal;
  data = import ../hosts/gru;
  variant = overrides: evaluate (lib.recursiveUpdate fixture overrides);
}
