{self, ...}: {
  flake.modules.nixos.mako = {
    config,
    lib,
    pkgs,
    ...
  }: {
    imports = [self.modules.nixos.panel];
    options.desktop.notifications.mako.enable = lib.mkEnableOption "mako instead of panel notifications";
    config.desktop.notifications.external = lib.mkIf config.desktop.notifications.mako.enable (pkgs.writeShellApplication {
      name = "session-notifications";
      text = ''
        exec ${lib.getExe pkgs.mako} -c ${pkgs.writeText "mako.conf" "max-history=0\n"}
      '';
    });
  };
}
