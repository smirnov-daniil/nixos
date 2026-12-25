{self}: {
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.sanctum.pecunia;
  ts = config.services.tailscale;
  package = self.packages.${pkgs.stdenv.hostPlatform.system}.pecunia;
  archive = "/var/lib/pecunia-inbox";
  group = "pecunia-inbox";
  api = "http://127.0.0.1:${toString cfg.api.port}";
  secret = lib.mkOption {type = lib.types.nonEmptyStr;};
  intake = role: credentials: let
    unit = "pecunia-${role}";
    bot = role == "bot";
  in {
    users.users.${unit} = {
      isSystemUser = true;
      inherit group;
    };
    sops.secrets = lib.genAttrs (builtins.attrValues credentials) (_: {
      restartUnits = ["${unit}.service"];
    });
    systemd.services.${unit} = {
      description = "Pecunia ${role}";
      wantedBy = ["multi-user.target"];
      after = ["systemd-tmpfiles-setup.service" "sops-install-secrets.service"] ++ lib.optional bot "network-online.target";
      wants = lib.optional bot "network-online.target";
      environment = {PECUNIA_ROOT = archive;} // lib.optionalAttrs (!bot) {PECUNIA_PORT = toString cfg.api.port;};
      serviceConfig =
        {
          User = unit;
          Group = group;
          LoadCredential = lib.mapAttrsToList (id: key: "${id}:${config.sops.secrets.${key}.path}") credentials;
          ExecStart = "${package}/bin/${unit}";
          Restart = "on-failure";
          RestartSec = 20;
          UMask = "0007";
          ProtectSystem = "strict";
          ReadWritePaths = [archive];
          ProtectHome = true;
          PrivateTmp = true;
          PrivateDevices = true;
          NoNewPrivileges = true;
          LimitCORE = 0;
          MemoryMax = "1G";
        }
        // lib.optionalAttrs (!bot) {
          IPAddressDeny = "any";
          IPAddressAllow = "localhost";
        };
    };
  };
in {
  options.sanctum.pecunia = {
    api = {
      enable = lib.mkEnableOption "Pecunia loopback intake";
      tokenSecret = secret;
      port = lib.mkOption {
        type = lib.types.port;
        default = 5018;
      };
      tailnetPort = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        description = "Private Tailscale Serve HTTPS port, or null for loopback only.";
      };
    };
    bot = {
      enable = lib.mkEnableOption "Pecunia Telegram long polling";
      tokenSecret = secret;
      ownerSecret = secret;
    };
  };
  config = lib.mkIf (cfg.enable && (cfg.api.enable || cfg.bot.enable)) (lib.mkMerge [
    {
      users.groups.${group} = {};
      systemd.tmpfiles.rules = [
        "d ${archive} 2770 root ${group} -"
        "f ${archive}/archive.sqlite 0660 root ${group} -"
      ];
    }
    (lib.mkIf cfg.bot.enable (intake "bot" {
      TELEGRAM_BOT_TOKEN = cfg.bot.tokenSecret;
      PECUNIA_TELEGRAM_ID = cfg.bot.ownerSecret;
    }))
    (lib.mkIf cfg.api.enable (intake "api" {PECUNIA_API_TOKEN = cfg.api.tokenSecret;}))
    (lib.mkIf cfg.api.enable {sanctum.tcpPorts.pecunia = [cfg.api.port];})
    (lib.mkIf (cfg.api.enable && cfg.api.tailnetPort != null) {
      assertions = [
        {
          assertion = ts.enable;
          message = "Pecunia tailnet HTTPS requires Tailscale.";
        }
      ];
      systemd.services.pecunia-https = {
        description = "Pecunia HTTPS on the tailnet";
        wantedBy = ["multi-user.target"];
        wants = ["tailscaled.service" "pecunia-api.service"];
        after = ["tailscaled.service" "pecunia-api.service"];
        serviceConfig = {
          ExecStart = "${ts.package}/bin/tailscale serve --https=${toString cfg.api.tailnetPort} ${api}";
          Restart = "always";
          RestartSec = 30;
        };
      };
    })
  ]);
}
