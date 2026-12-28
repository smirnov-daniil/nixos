{
  self,
  inputs,
  ...
}: {
  flake.modules.nixos.niri = {
    pkgs,
    lib,
    config,
    ...
  }: let
    enabled = config.desktop.enable && config.programs.niri.enable;
    session = import ./_session.nix {inherit config pkgs self;};
  in {
    imports = [self.modules.nixos.desktop-session ./_niri-options.nix];
    options.programs.niri.package = lib.mkOption {
      apply = package:
        if !enabled
        then package
        else
          import ../../packages/niri/_session.nix (session.common
            // {
              inherit inputs package;
              inherit (config.desktop-session) niri;
              terminalExecArgs = session.terminal.execArgs;
              idle = session.idle "'${lib.getExe package} msg action power-off-monitors'";
            });
    };
    config = lib.mkIf enabled {
      desktop-session.commands.niri = "niri-session";
      systemd.user.services.niri.environment = session.environment;
    };
  };
}
