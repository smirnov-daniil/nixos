{self, ...}: {
  flake.modules.nixos.quickshell = {
    lib,
    config,
    pkgs,
    ...
  }: let
    cfg = config.desktop.panel.quickshell;
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
    terminal = config.desktop.terminal;
    panel = import ../../packages/_quickshell-panel.nix {
      inherit pkgs;
      external = !cfg.enable || config.desktop.notifications.external != null;
      shell = packages.quickshellWrapped.override ({
          package = cfg.package.quickshellBase or cfg.package;
          iconTheme = config.desktop-session.icons.name;
        }
        // lib.optionalAttrs (terminal != null) {terminalCommand = terminal.command;});
    };
  in {
    imports = [
      self.modules.nixos.panel
      self.modules.nixos.terminal
      self.modules.nixos.appearance
    ];
    options.desktop.panel.quickshell = {
      enable = lib.mkEnableOption "Quickshell as the session panel";
      install = lib.mkOption {
        type = lib.types.bool;
        default = cfg.enable;
        description = "Install the Quickshell wrapper in the system profile.";
      };
      package = lib.mkPackageOption pkgs "quickshell" {};
    };
    config = {
      desktop.panel.provider = lib.mkIf cfg.enable panel;
      environment.systemPackages = lib.mkIf cfg.install [panel.package];
    };
  };
}
