{
  inputs,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    inherit (inputs.nixpkgs) lib;
    evaluate = extra:
      (lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.sanctum-skinem
          self.nixosModules.sanctum-homepage
          {
            boot.isContainer = true;
            system.stateVersion = "25.11";
            sanctum = {
              domain = "example.org";
              skinem.enable = true;
              homepage.enable = true;
            };
          }
          extra
        ];
      }).config;
    web = evaluate {};
    aggregate =
      (lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.sanctum
          {
            boot.isContainer = true;
            system.stateVersion = "25.11";
            sanctum.skinem.enable = true;
          }
        ];
      }).config;
    bot = {
      sanctum.skinem.secrets.TELEGRAM_BOT_TOKEN = "skinem/bot";
      sops.defaultSopsFile = ../hosts/tai-lung/secrets/secrets.yaml;
      sops.age.keyFile = "/tmp/test-age-key";
    };
    credentials = evaluate {
      imports = [bot];
      sanctum.skinem.secrets.WEBHOOK_SECRET = "skinem/webhook";
    };
    polling = evaluate {
      imports = [bot];
      sanctum.skinem.environment.TELEGRAM_MODE = "polling";
    };
    private = evaluate {
      sanctum.nginx.httpsPort = 9443;
      sanctum.skinem = {
        grpcPort = 25051;
        gatewayPort = 18080;
        webhookPort = 18081;
      };
      sanctum.services.skinem.allowedNetworks = ["192.0.2.0/24"];
    };
    privateEnv = private.systemd.services.skinem-server.environment;
    samePorts = evaluate {sanctum.skinem.healthPort = 9080;};
    customDatabasePort = evaluate {services.postgresql.settings.port = 5544;};
    external = {
      sanctum.skinem = {
        localDatabase = false;
        secrets.DATABASE_URL = "skinem/external";
      };
      inherit (bot) sops;
    };
    remote = evaluate external;
    databaseError = "skinem: use localDatabase or set DATABASE_URL once in secrets or environment.";
    failures = config: map (item: item.message) (builtins.filter (item: !item.assertion) config.assertions);
    routes = config: config.services.nginx.virtualHosts."split.example.org".locations;
    dashboard = lib.concatMap (group: group.Services or []) web.services.homepage-dashboard.services;
    link = (lib.mergeAttrsList dashboard)."Скинемся";
    invariants = assert !web.services.skinem.envoy.enable;
    assert aggregate.sanctum.nginx.enable;
    assert polling.systemd.services.skinem-server.environment.TELEGRAM_MODE == "polling";
    assert customDatabasePort.systemd.services.skinem-server.environment.DATABASE_URL == "postgresql:///skinem?host=/run/postgresql&port=5544";
    assert lib.elem "postgresql.target" web.systemd.services.skinem-server.after;
    assert lib.elem "postgresql.target" web.systemd.services.skinem-server.requires;
    assert !remote.services.postgresql.enable && failures remote == [];
    assert !(remote.system.switch.inhibitors ? "sanctum.postgresql.schema");
    assert web.system.switch.inhibitors."sanctum.postgresql.schema" == web.services.postgresql.package.psqlSchema;
    assert !(lib.elem "postgresql.target" remote.systemd.services.skinem-server.requires);
    assert !(remote.systemd.services.skinem-server.environment ? DATABASE_URL);
    assert remote.systemd.services.skinem-server.serviceConfig.LoadCredential == ["DATABASE_URL:/run/secrets/skinem/external"];
    assert failures (evaluate {sanctum.skinem.localDatabase = false;}) == [databaseError];
    assert failures (evaluate {sanctum.skinem.environment.DATABASE_URL = "postgresql:///wrong";}) == [databaseError];
    assert lib.elem databaseError (failures (evaluate {
      imports = [external];
      sanctum.skinem.environment.DATABASE_URL = "postgresql:///wrong";
    }));
    assert failures (evaluate {services.postgresql.settings.unix_socket_directories = "/tmp";}) == ["sanctum.skinem needs the local PostgreSQL socket at /run/postgresql."];
    assert web.systemd.services.skinem-server.serviceConfig.User == "skinem";
    assert web.systemd.services.skinem-server.serviceConfig.KillMode == "mixed";
    assert web.systemd.services.skinem-server.serviceConfig.LoadCredential == [];
    assert web.systemd.services.skinem-server.environment.DATABASE_URL == "postgresql:///skinem?host=/run/postgresql&port=5432";
    assert (routes web)."/".proxyPass == null;
    assert (routes web)."/skinem.v1.SplitService/".proxyPass == "http://127.0.0.1:9080";
    assert !(routes web ? "= /tg/webhook") && !(routes polling ? "= /tg/webhook");
    assert (routes credentials)."= /tg/webhook".proxyPass == "http://127.0.0.1:9081";
    assert link.href == "https://split.example.org";
    assert link.siteMonitor == "http://127.0.0.1:9083/healthz";
    assert link.widget.url == "http://127.0.0.1:9083/status.json";
    assert !builtins.elem 9083 web.networking.firewall.allowedTCPPorts;
    assert builtins.length credentials.systemd.services.skinem-server.serviceConfig.LoadCredential == 2;
    assert !(credentials.systemd.services.skinem-server.environment ? TELEGRAM_BOT_TOKEN);
    assert builtins.elem "skinem-server.service" credentials.sops.secrets."skinem/bot".restartUnits;
    assert failures polling == [] && failures private == [];
    assert private.services.skinem.port == 25051;
    assert (routes private)."/skinem.v1.SplitService/".proxyPass == "http://127.0.0.1:18080";
    assert privateEnv.WEBHOOK_PORT == "18081";
    assert privateEnv.WEBAPP_URL == "https://split.example.org:9443/";
    assert privateEnv.WEBHOOK_URL == "https://split.example.org:9443/tg/webhook";
    assert lib.hasInfix "allow 192.0.2.0/24;\ndeny all;" private.services.nginx.virtualHosts."split.example.org".extraConfig;
    assert failures samePorts == ["sanctum: TCP port 9080 must be nonzero and unique for skinem.gateway, skinem.health."];
    assert failures (evaluate bot) == ["skinem: webhook mode requires WEBHOOK_SECRET when the bot is enabled."]; true;
  in {
    checks = {
      skinem-gateway =
        pkgs.runCommand "skinem-gateway" {
          nativeBuildInputs = [pkgs.jq];
          configFile = lib.last (lib.splitString " " private.systemd.services.skinem-gateway.serviceConfig.ExecStart);
        } ''
          jq -e '.static_resources | .listeners[0].address.socket_address.port_value == 18080 and
            ([.clusters[] | {key: .name, value: .load_assignment.endpoints[].lb_endpoints[].endpoint.address.socket_address.port_value}] |
              from_entries == {skinem_bot: 18081, skinem_grpc: 25051})' "$configFile"
          touch "$out"
        '';
      skinem-probes =
        pkgs.runCommand "skinem-probes" {
          nativeBuildInputs = [pkgs.python3];
        } ''
          export PYTHONDONTWRITEBYTECODE=1
          PYTHONPATH=${../nixos/features/sanctum/skinem} python ${./skinem/test_health.py} -v
          touch "$out"
        '';
      skinem-invariants = assert invariants; pkgs.runCommand "skinem-invariants" {} "touch $out";
      skinem-credentials =
        pkgs.runCommand "skinem-credentials" {
          nativeBuildInputs = [pkgs.secretspec pkgs.python3];
          webManifest = web.systemd.services.skinem-server.environment.SECRETSPEC_FILE;
          credentialManifest = credentials.systemd.services.skinem-server.environment.SECRETSPEC_FILE;
        } ''
          export HOME="$TMPDIR"
          # These are synthetic fixtures, not deployment secrets.
          secretspec run --file "$webManifest" --profile production -- \
            python -c 'import os; assert os.environ["SKINEM_PUBLIC_ORIGIN"] == "https://split.example.org"; assert os.environ["DATABASE_URL"].startswith("postgresql:///skinem?"); assert not os.environ.get("CLICKHOUSE_URL")'
          export CREDENTIALS_DIRECTORY="$TMPDIR/credentials"
          mkdir -m 700 "$CREDENTIALS_DIRECTORY"
          printf '%s' 'fixture-bot-token' > "$CREDENTIALS_DIRECTORY/TELEGRAM_BOT_TOKEN"
          printf '%s' 'fixture-webhook-secret' > "$CREDENTIALS_DIRECTORY/WEBHOOK_SECRET"
          export TELEGRAM_BOT_TOKEN=incorrect-environment-fallback
          secretspec run --file "$credentialManifest" --profile production -- \
            python -c 'import os; assert os.environ["TELEGRAM_BOT_TOKEN"] == "fixture-bot-token"; assert os.environ["WEBHOOK_SECRET"] == "fixture-webhook-secret"'
          # Missing credentials must not silently fall back to the inherited token.
          export CREDENTIALS_DIRECTORY="$TMPDIR/missing-credentials"
          mkdir -m 700 "$CREDENTIALS_DIRECTORY"
          if secretspec run --file "$credentialManifest" --profile production -- true; then
            echo 'Missing systemd credentials unexpectedly accepted' >&2
            exit 1
          fi
          touch "$out"
        '';
    };
  };
}
