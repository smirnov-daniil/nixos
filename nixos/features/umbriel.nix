{self, ...}: {
  flake.modules.nixos.umbriel = {
    pkgs,
    lib,
    config,
    ...
  }: let
    session = import ./_session.nix {inherit config pkgs self;};
    umbriel = config.programs.umbriel.package;
  in {
    imports = [self.modules.nixos.desktop-session];
    config = lib.mkIf (config.desktop.enable && config.programs.umbriel.enable) {
      systemd.user.services.umbriel.environment = session.environment;
      desktop-session.commands.umbriel = "${umbriel}/bin/start-umbriel";
      environment.etc."xdg/umbriel/config.toml".source = import ../../packages/umbriel/_session.nix (session.common
        // {
          idle = session.idle "'${umbriel}/bin/umbriel msg dpms-off' resume '${umbriel}/bin/umbriel msg dpms-on'";
        });
    };
  };
}
