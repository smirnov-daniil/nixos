import ../_service.nix "uptime-kuma" ({
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: let
  monitors = import ./_monitors.nix config;
  settings = pkgs.writeText "kuma-monitors.json" (builtins.toJSON monitors);
  client = "${config.services.uptime-kuma.package}/lib/node_modules/uptime-kuma/node_modules/socket.io-client";
in {
  config = {
    sanctum.tcpPorts.uptime-kuma = [(lib.toInt monitors.port)];
    services.uptime-kuma = {
      enable = true;
      settings.HOST = "127.0.0.1";
    };
    systemd.services.uptime-kuma.unitConfig.ConditionPathExists = sanctum.media.requiredPaths or [];
    environment.systemPackages = [
      (pkgs.writeShellScriptBin "tai-kuma-monitors" ''
        export KUMA_MONITORS=${settings}
        exec ${pkgs.python3}/bin/python3 -I -B ${./kuma.py} ${lib.getExe pkgs.nodejs} ${./kuma.js} ${client} "$@"
      '')
    ];
  };
})
