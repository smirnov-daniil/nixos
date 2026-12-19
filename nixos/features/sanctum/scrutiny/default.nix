import ../_service.nix "scrutiny" ({
  config,
  lib,
  pkgs,
  sanctum,
  ...
}: let
  inherit (config.services) scrutiny;
in {
  imports = [../_credentials.nix];
  config = {
    sanctum.tcpPorts = {
      scrutiny = [scrutiny.settings.web.listen.port];
      influxdb2 = [scrutiny.settings.web.influxdb.port];
    };
    sanctum.generatedCredentials.scrutiny = ["scrutiny"];
    services.scrutiny = {
      enable = true;
      settings.web.listen = {
        host = "127.0.0.1";
        port = lib.mkDefault 8085;
      };
    };
    services.influxdb2.settings.http-bind-address = "127.0.0.1:${toString scrutiny.settings.web.influxdb.port}";
    systemd.services = {
      scrutiny-collector = lib.mkIf scrutiny.collector.enable {
        unitConfig.ConditionPathExists = sanctum.media.requiredPaths or [];
      };
      scrutiny = {
        unitConfig.ConditionPathExists = sanctum.media.requiredPaths or [];
        serviceConfig.ExecStart = lib.mkForce (pkgs.writeShellScript "scrutiny-start" ''
          set -eu
          SCRUTINY_WEB_INFLUXDB_TOKEN=$(<"$CREDENTIALS_DIRECTORY/scrutiny")
          SCRUTINY_WEB_INFLUXDB_INIT_PASSWORD=$(printf '%s' "$SCRUTINY_WEB_INFLUXDB_TOKEN" | ${pkgs.coreutils}/bin/sha256sum | ${pkgs.coreutils}/bin/cut -c1-48)
          export SCRUTINY_WEB_INFLUXDB_TOKEN SCRUTINY_WEB_INFLUXDB_INIT_PASSWORD
          exec ${lib.getExe scrutiny.package} start --config /run/scrutiny/config.yaml
        '');
      };
    };
  };
})
