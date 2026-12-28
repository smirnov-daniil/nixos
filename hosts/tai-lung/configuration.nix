{
  inputs,
  self,
  ...
}: {
  config,
  lib,
  ...
}: let
  homeLan = import ../../lib/lan-plan.nix {inherit lib;} (import ../../profiles/home-lan.nix);
  sshPolicy = ./_ssh.nix;
  local = import ./_local.nix;
  volumes = import ./_volumes.nix {inherit lib;};
  inherit (config.sanctum) media;
  secrets = (import ../_secrets.nix).tai-lung;
  admin = config.preferences.user.name;
  public = {
    enable = true;
    allowedNetworks = lib.mkDefault [];
  };
in {
  imports = [
    (import ./_minecraft.nix {
      inherit inputs;
      inherit (local) minecraftVersion;
    })
    inputs.sops-nix.nixosModules.default
    self.nixosModules.base
    self.nixosModules.user-account
    (import ./_accounts.nix {inherit (local) wheel sshKeys;})
    self.nixosModules.deploy-rs-server
    ((lib.modules.importApply sshPolicy {inherit (local) deployFrom;}) // {key = sshPolicy;})
    (import ./_deploy-sudo.nix {inherit (local) deployActivationOnly;})
    (import ./_operator.nix {inherit (local) operatorUnits;})
    (import ./_lan.nix {
      inherit homeLan;
      inherit (local) lan;
    })
    (import ./_tailscale.nix {inherit (local) meshRouting meshOpenFirewall meshSsh acceptMeshDns;})
    (import ./_homepage.nix {widgetKeys = secrets.homepage;})
    ./_private.nix
    ./_always-on.nix
    ./_openvpn-manual.nix
    # self.nixosModules.general
    self.nixosModules.sanctum
    self.nixosModules.sanctum-media-browsec
    (import ./_media-storage.nix {inherit volumes;})
    ./_media.nix
    (import ./_media-services.nix {inherit homeLan;})
    self.nixosModules.rex-session
  ];

  preferences.user.name = "server";
  features.rex-session = {
    enable = true;
    user = admin;
  };

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };

  features.mesh.trustInterface = local.trustMeshInterface;

  networking = {
    firewall = {
      enable = true;
      allowedTCPPorts = [1234];
      allowedUDPPorts = [500 4500 1701];
      checkReversePath = "loose";
    };
    interfaces.wlan0.useDHCP = false;
  };

  sops = {
    defaultSopsFile = secrets.file;
    defaultSopsFormat = "yaml";
    age.keyFile = "${config.users.users.${admin}.home}/.config/sops/age/keys.txt";
  };

  services = {
    blueman.enable = true;
    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
      };
    };
    scrutiny.collector.schedule = "*-*-* 06,18:10:00";
    minecraft-servers = {
      enable = true;
      eula = true;
      openFirewall = true;
      servers.minecraft-server = {
        enable = true;
        serverProperties = {
          gamemode = "survival";
          difficulty = "hard";
          simulation-distance = 32;
        };
        jvmOpts = "-Xmx6G -Xms2G";
      };
    };
  };

  zramSwap = {
    enable = true;
    algorithm = "lz4";
    memoryPercent = 100;
    priority = 999;
  };

  sanctum = {
    displayName = "Tai Lung";
    scrutiny.enable = true;
    uptime-kuma.enable = true;
    domain = "ssmirnovd.online";
    nginx = {
      enable = true;
      acmeEmail = "ssmirnovd@bk.ru";
      # Inbound TCP/22 is filtered upstream; SSH rides the HTTPS port instead.
      sshOverTls.enable = true;
    };
    # Cockpit remains public; restrict browser access with
    # sanctum.services.cockpit.allowedNetworks = ["100.64.0.0/10"].
    ttyd.enable = true;
    cockpit = public;
    croc.enable = true;
    git = {
      enable = true;
      repositories = ["nixos" "pecunia" "tributum" "browsec-headless"];
    };
    pecunia = {
      enable = true;
      api = {
        enable = true;
        tokenSecret = secrets.pecunia.api.PECUNIA_API_TOKEN;
        tailnetPort = lib.mkIf config.services.tailscale.enable 9444;
      };
      bot = {
        enable = true;
        tokenSecret = secrets.pecunia.bot.TELEGRAM_BOT_TOKEN;
        ownerSecret = secrets.pecunia.bot.PECUNIA_TELEGRAM_ID;
      };
    };
    vaultwarden = public;
    homepage = {
      enable = true;
      title = config.sanctum.displayName;
      temperatureSensor = "Package id 0";
      overview = {
        enable = true;
        mediaDisk = media.mediaDir;
        mediaWidgets = false;
      };
    };
    microbin = public;
    skinem =
      public
      // {
        secrets = secrets.skinem;
        environment = let
          relay = "https://skinem-telegram-relay.danogun.workers.dev";
        in {
          SKINEM_TELEGRAM_GROUPS = "1";
          TELEGRAM_API_BASE = relay;
          WEBHOOK_URL = "${relay}/tg/webhook";
          TELEGRAM_LOGIN_API_BASE = relay;
          TELEGRAM_LOGIN_CLIENT_ID = "7528531098";
          TELEGRAM_LOGIN_REDIRECT_URI = "${config.sanctum.services.skinem.url}/";
        };
      };
  };

  # The apex certificate expired in April 2026. ARI makes lego send its serial
  # as `replaces`, Let's Encrypt rejects the order with 404 because it no longer
  # knows that certificate, and lego only retries without it on 409. Drop this
  # once the certificate has renewed.
  security.acme.certs = lib.mkIf config.sanctum.nginx.enable {
    ${config.sanctum.domain}.extraLegoRenewFlags = ["--ari-disable"];
  };
}
