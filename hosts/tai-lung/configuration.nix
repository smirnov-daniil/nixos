{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.tai-lung-configuration = {
    config,
    lib,
    ...
  }: let
    homeLan = import ../../lib/lan-plan.nix {inherit lib;} (import ../../profiles/home-lan.nix);
    sshPolicy = ../../nixos/hosts/tai-lung/_ssh.nix;
    local = import ../../nixos/hosts/tai-lung/_local.nix;
    volumes = import ../../nixos/hosts/tai-lung/_volumes.nix {inherit lib;};
    inherit (config.sanctum) media;
    secrets = (import ../_secrets.nix).tai-lung;
    admin = config.preferences.user.name;
    mediaEnabled = lib.mkDefault media.enable;
    public = {
      enable = true;
      allowedNetworks = lib.mkDefault [];
    };
    indexers = import ../../nixos/hosts/tai-lung/_indexers.nix {
      inherit lib;
      prowlarr.indexers = {
        noname = ["NoNaMe Club" "NoNaMe ClubL" "NNM-Club"];
        rutracker = ["RuTracker" "RuTracker.org"];
      };
      prowlarr.flareSolverrIndexers = ["noname" "rutracker"];
      musicFetch.albumIndexers = ["noname" "rutracker"];
    };
  in {
    imports = [
      (import ../../nixos/hosts/tai-lung/_minecraft.nix {
        inherit inputs;
        inherit (local) minecraftVersion;
      })
      inputs.sops-nix.nixosModules.default
      self.nixosModules.base
      self.nixosModules.user-account
      (import ../../nixos/hosts/tai-lung/_accounts.nix {inherit (local) wheel sshKeys;})
      self.nixosModules.deploy-rs-server
      ((lib.modules.importApply sshPolicy {inherit (local) deployFrom;}) // {key = sshPolicy;})
      (import ../../nixos/hosts/tai-lung/_deploy-sudo.nix {inherit (local) deployActivationOnly;})
      (import ../../nixos/hosts/tai-lung/_operator.nix {inherit (local) operatorUnits;})
      (import ../../nixos/hosts/tai-lung/_lan.nix {
        inherit homeLan;
        inherit (local) lan;
      })
      (import ../../nixos/hosts/tai-lung/_tailscale.nix {inherit (local) meshRouting meshOpenFirewall meshSsh acceptMeshDns;})
      (import ../../nixos/hosts/tai-lung/_homepage.nix {widgetKeys = secrets.homepage;})
      ../../nixos/hosts/tai-lung/_private.nix
      ../../nixos/hosts/tai-lung/_always-on.nix
      ../../nixos/hosts/tai-lung/_openvpn-manual.nix
      # self.nixosModules.general
      self.nixosModules.intel
      self.nixosModules.net
      self.nixosModules.mesh-tailscale
      self.nixosModules.nix
      self.nixosModules.sanctum
      self.nixosModules.sanctum-media-browsec
      (import ../../nixos/hosts/tai-lung/_media-storage.nix {inherit volumes;})
      ./_media.nix
      self.nixosModules.rex-session
    ];

    system.stateVersion = "25.05";

    preferences = {
      hostname = "tai-lung";
      user.name = "server";
    };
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
      networkmanager.enable = true;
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
      browsec-headless = {
        country = "de";
        auth.sourceCountry = "ru";
      };
      recyclarr.schedule = "Sun *-*-* 05:15:00";
      scrutiny.collector.schedule = "*-*-* 06,18:10:00";
      btrfs.autoScrub = {
        enable = true;
        interval = "Sun *-*-01..07 04:00:00";
      };
      flaresolverr.enable = mediaEnabled;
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

    time.timeZone = "Europe/Moscow";

    zramSwap = {
      enable = true;
      algorithm = "lz4";
      memoryPercent = 100;
      priority = 999;
    };

    sanctum = {
      displayName = "Tai Lung";
      media.jellyfinAdmin = admin;
      jellystat.enable = mediaEnabled;
      scrutiny.enable = true;
      uptime-kuma.enable = true;
      media.backup.enable = true;
      media.beets.enable = true;
      media.report.enable = true;
      media.recyclarr = {
        enable = true;
        instancePrefix = "tai";
        profileName = "Tai Lung 1080p";
        profiles = {
          radarr = "0896c29d74de619df168d23b98104b22";
          sonarr = "9d142234e45d6143785ac55f5a9e8dc9";
        };
      };
      media.unpackerr.enable = true;
      media.yandexMusic = {
        enable = true;
        user = admin;
      };
      media.musicFetch = {
        enable = lib.mkDefault (media.enable && media.browsec.enable && media.yandexMusic.enable);
        albumUid = 951;
        soulUid = 952;
        allowedNetworks = ["${homeLan.gateway}/32"];
        indexers = indexers.albums;
        maxAlbums = 5;
        maxTracks = 20;
        reserveGiB = 100;
      };
      media.preferences = {
        applications = ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"];
        extraVideoLibraries = ["Сериалы" "Series"];
        flareSolverrIndexers = lib.optionals config.services.flaresolverr.enable indexers.flareSolverr;
      };
      navidrome = public // {enable = mediaEnabled;};
      feishin = public // {enable = lib.mkDefault config.sanctum.navidrome.enable;};
      media.browsec = {
        enable = mediaEnabled;
        operators = [admin];
        noProxy = [homeLan.hosts.tai-lung.ip];
      };
      media.trackfs = {
        enable = true;
        mappedAlbums = [
          "Metallica/72 Seasons"
          "Metallica/Death Magnetic"
          "Metallica/Reload"
          "Сектор Газа/Гуляй, мужик!"
          "Сектор Газа/Зловещие мертвецы"
          "Сектор Газа/Ядрена вошь"
        ];
      };
      updaterr = {
        enable = mediaEnabled;
        autoDownload = true;
        addGoblinTrack = true;
        minSeeders = 3;
        maxMovieGiB = 20;
        maxEpisodeGiB = 5;
        encryptedLogin = "${config.sanctum.media.stateDir}/.updaterr-qbit.cred";
      };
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
  };
}
