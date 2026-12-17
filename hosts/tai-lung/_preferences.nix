{
  config,
  lib,
  pkgs,
  ...
}: let
  settings = import ./media/_preferences.nix {inherit pkgs;};
  inherit (config.sanctum.media) stateDir;
in {
  systemd.services =
    lib.mapAttrs (name: _: {
      serviceConfig.ExecStartPre =
        (
          if name == "jellyfin"
          then lib.mkForce
          else lib.mkAfter
        ) [
          (settings.command name stateDir)
        ];
    })
    settings.configs;
}
