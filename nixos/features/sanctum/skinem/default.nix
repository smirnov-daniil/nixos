import ../_service.nix "skinem" ({
  cfg,
  config,
  http,
  inputs,
  lib,
  pkgs,
  sanctum,
  self,
  ...
}: let
  upstream = inputs.skinem;
  packages = upstream.packages.${pkgs.stdenv.hostPlatform.system};
  definitions = builtins.fromTOML (builtins.readFile "${upstream}/secretspec.toml");
  service = sanctum.services.skinem;
  pg = import ../_postgresql.nix {
    inherit config lib;
    name = "skinem";
  };
  databaseSources = [cfg.localDatabase (cfg.secrets ? DATABASE_URL) (cfg.environment ? DATABASE_URL)];
  environment =
    {
      SKINEM_PUBLIC_ORIGIN = service.url;
      CLICKHOUSE_URL = "";
      TELEGRAM_MODE = "webhook";
      WEBHOOK_PORT = toString cfg.webhookPort;
      WEBAPP_URL = "${service.url}/";
      WEBHOOK_URL = "${service.url}/tg/webhook";
    }
    // lib.optionalAttrs cfg.localDatabase {
      DATABASE_URL = "postgresql:///skinem?host=${pg.socket}&port=${pg.port}";
    }
    // cfg.environment;
  webhook = cfg.secrets ? TELEGRAM_BOT_TOKEN && environment.TELEGRAM_MODE == "webhook";
  secretNames = builtins.attrNames cfg.secrets;
  declarations =
    definitions.profiles.default
    // definitions.profiles.production
    // lib.genAttrs (builtins.attrNames environment ++ secretNames) (name: {
      description = "Runtime setting ${name}";
      required = true;
    });
  manifest = (pkgs.formats.toml {}).generate "skinem-systemd-secretspec.toml" {
    inherit (definitions) project;
    profiles.production = lib.mapAttrs (name: declaration:
      (builtins.removeAttrs declaration ["providers" "ref" "default"])
      // (
        if builtins.hasAttr name cfg.secrets
        then {
          required = true;
          providers = ["systemd-credential"];
        }
        else if builtins.hasAttr name environment
        then {
          required = false;
          default = environment.${name};
          providers = ["env"];
        }
        else {
          required = declaration.required or false;
          providers = ["env"];
        }
      ))
    declarations;
  };
  server = pkgs.writeShellScript "skinem-with-credentials" ''
    exec ${pkgs.secretspec}/bin/secretspec run \
      --file ${manifest} --profile production \
      -- ${config.services.skinem.package}/bin/skinem-server
  '';
  gatewayConfig =
    pkgs.runCommand "skinem-gateway.json" {
      nativeBuildInputs = [pkgs.remarshal pkgs.jq];
      ports = builtins.toJSON {
        grpc_web = cfg.gatewayPort;
        skinem_grpc = cfg.grpcPort;
        skinem_bot = cfg.webhookPort;
      };
    } ''
      yaml2json ${upstream}/deploy/envoy.yaml | jq -e --argjson ports "$ports" '
        def port($name):
          if .address == "127.0.0.1" and .port_value and $ports[$name]
          then .port_value = $ports[$name] else error("unexpected Envoy socket") end;
        .static_resources |= (
          if ([.listeners[].name, .clusters[].name] | sort) != ($ports | keys)
          then error("unexpected Envoy endpoints") else . end
          | .listeners[] |= (.name as $name | .address.socket_address |= port($name))
          | .clusters[] |= (.name as $name | .load_assignment.endpoints[].lb_endpoints[].endpoint.address.socket_address |= port($name))
        )' > "$out"
      ${pkgs.envoy-bin}/bin/envoy --mode validate -c "$out"
    '';
  probeConfig = pkgs.writeText "skinem-probes.json" (builtins.toJSON {
    port = cfg.healthPort;
    inherit (service) domain url;
    inherit (sanctum.nginx) httpsPort;
    systemctl = "${pkgs.systemd}/bin/systemctl";
    curl = "${pkgs.curl}/bin/curl";
    units =
      ["skinem-server.service" "skinem-gateway.service" "nginx.service"]
      ++ lib.optional cfg.localDatabase "postgresql.service";
    tcp = {
      backend = cfg.grpcPort;
      gateway = cfg.gatewayPort;
    };
    databaseSocket =
      if cfg.localDatabase
      then "${pg.socket}/.s.PGSQL.${pg.port}"
      else null;
  });
in {
  imports = [
    self.nixosModules.sanctum-nginx
    upstream.nixosModules.default
    inputs.sops-nix.nixosModules.default
  ];
  description = "skinem with nginx, systemd and optional SOPS credentials";
  options = {
    grpcPort = lib.mkOption {
      type = lib.types.port;
      default = 50051;
    };
    gatewayPort = lib.mkOption {
      type = lib.types.port;
      default = 9080;
    };
    webhookPort = lib.mkOption {
      type = lib.types.port;
      default = 9081;
    };
    healthPort = lib.mkOption {
      type = lib.types.port;
      default = 9083;
    };
    localDatabase = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Create a local skinem database with Unix-socket peer authentication (no password).";
    };
    secrets = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      example = {TELEGRAM_BOT_TOKEN = "skinem/telegram/bot-token";};
      description = "Environment variable -> SOPS key in the host's secrets file. Values are key names, never secrets.";
    };
    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      description = "Non-secret runtime settings; secret values belong in secrets.";
    };
    homepage.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
    };
  };

  registry = {
    domain = lib.mkDefault "split.${sanctum.domain}";
    reverseProxy = false;
    description = "Shared bills and balances";
    homepage = {
      enable = cfg.homepage.enable;
      name = "Скинемся";
      description = "Shared bills and balances";
      icon = "mdi-receipt-text";
      siteMonitor = "http://127.0.0.1:${toString cfg.healthPort}/healthz";
      widget = {
        type = "customapi";
        url = "http://127.0.0.1:${toString cfg.healthPort}/status.json";
        refreshInterval = 30000;
        mappings = [
          {
            field = "status";
            label = "Status";
          }
          {
            field = "passed";
            label = "Checks passed";
          }
          {
            field = "total";
            label = "Checks total";
          }
        ];
      };
    };
  };

  config = {
    assertions =
      [
        {
          assertion = sanctum.nginx.enable;
          message = "sanctum.skinem requires sanctum.nginx.enable.";
        }
        {
          assertion = !service.reverseProxy && environment.WEBHOOK_PORT == toString cfg.webhookPort && environment.SKINEM_PUBLIC_ORIGIN == service.url;
          message = "skinem: configure the public URL and webhook port via domain, nginx.httpsPort and webhookPort.";
        }
        {
          assertion = lib.all (name: builtins.match "[A-Z][A-Z0-9_]*" name != null) secretNames;
          message = "skinem: credential names must be uppercase environment variable names.";
        }
        {
          assertion = lib.count lib.id databaseSources == 1;
          message = "skinem: use localDatabase or set DATABASE_URL once in secrets or environment.";
        }
        {
          assertion = lib.intersectLists secretNames (builtins.attrNames cfg.environment ++ ["WEBHOOK_PORT" "SKINEM_PUBLIC_ORIGIN" "TELEGRAM_MODE"]) == [];
          message = "skinem: keep credentials separate from environment and Nix-managed listener settings.";
        }
        {
          assertion = webhook -> cfg.secrets ? WEBHOOK_SECRET;
          message = "skinem: webhook mode requires WEBHOOK_SECRET when the bot is enabled.";
        }
      ]
      ++ lib.optional cfg.localDatabase pg.socketCheck;
    system.switch.inhibitors = lib.mkIf cfg.localDatabase pg.inhibitors;
    sanctum.nginx.enable = lib.mkDefault true;
    sanctum.tcpPorts = {
      "skinem.grpc" = [cfg.grpcPort];
      "skinem.gateway" = [cfg.gatewayPort];
      "skinem.health" = [cfg.healthPort];
      "skinem.webhook" = lib.optional webhook cfg.webhookPort;
    };
    sops.secrets = lib.listToAttrs (map (name:
      lib.nameValuePair cfg.secrets.${name} {
        restartUnits = ["skinem-server.service"];
      })
    secretNames);
    users.groups.skinem = {};
    users.users.skinem = {
      isSystemUser = true;
      group = "skinem";
    };

    services = {
      nginx.virtualHosts = http.secure service.domain (import ./_virtual-host.nix {
        inherit cfg http lib service webhook;
        webapp = packages.skinem-webapp;
      });
      postgresql = lib.mkIf cfg.localDatabase (pg.setup
        // {
          authentication = lib.mkBefore "local skinem skinem peer";
        });
      skinem = {
        enable = true;
        package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.skinem-server;
        port = cfg.grpcPort;
        webapp.enable = false;
        envoy.enable = false;
        clickhouseUrl = environment.CLICKHOUSE_URL;
      };
    };

    systemd.services = {
      skinem-server = {
        after = lib.optional cfg.localDatabase "postgresql.target" ++ lib.optional (secretNames != []) "sops-install-secrets.service";
        requires = lib.optional cfg.localDatabase "postgresql.target";
        environment =
          (lib.mapAttrs (_: value: lib.mkForce value)
            (lib.filterAttrs (name: _: !(builtins.hasAttr name cfg.secrets)) environment))
          // {
            SECRETSPEC_FILE = toString manifest;
            XDG_STATE_HOME = "/var/lib/skinem";
          };
        serviceConfig = {
          ExecStart = lib.mkForce server;
          # secretspec forwards SIGTERM itself; a cgroup-wide signal would hit the server
          # twice, exit 143 and fail switch-to-configuration, so deploy-rs rolls back.
          KillMode = "mixed";
          DynamicUser = lib.mkForce false;
          User = "skinem";
          Group = "skinem";
          StateDirectory = "skinem";
          StateDirectoryMode = "0700";
          LoadCredential = map (name: "${name}:${config.sops.secrets.${cfg.secrets.${name}}.path}") secretNames;
          UnsetEnvironment = ["OTEL_EXPORTER_OTLP_ENDPOINT"];
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
          UMask = "0077";
        };
      };
      skinem-gateway = {
        description = "skinem private gRPC-Web gateway";
        wantedBy = ["multi-user.target"];
        after = ["skinem-server.service"];
        serviceConfig = {
          # Upstream release binary: nixpkgs' Bazel source build of envoy breaks
          # regularly (drifting deps hash, vendored code vs. newer GCC).
          ExecStart = "${pkgs.envoy-bin}/bin/envoy -c ${gatewayConfig}";
          DynamicUser = true;
          Restart = "on-failure";
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = true;
        };
      };
      skinem-health = {
        description = "skinem read-only availability probes for Homepage";
        wantedBy = ["multi-user.target"];
        after = ["skinem-gateway.service" "nginx.service"];
        serviceConfig = {
          ExecStart = "${pkgs.python3}/bin/python3 ${./health.py} ${probeConfig}";
          DynamicUser = true;
          Restart = "on-failure";
          NoNewPrivileges = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          PrivateTmp = true;
        };
      };
    };
  };
})
