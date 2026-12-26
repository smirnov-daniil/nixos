{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.tai-lung-configuration = {
    config,
    lib,
    pkgs,
    ...
  }: let
    lan = "enp3s0";
    homeLan = import ../../lib/lan-plan.nix {inherit lib;} (import ../../profiles/home-lan.nix);
    volumes = import ./_volumes.nix {inherit lib;};
    inherit (config.sanctum) homepage media;
    widgets = homepage.enable && homepage.overview.enable && homepage.overview.mediaWidgets && media.enable;
    secrets = (import ../_secrets.nix).tai-lung;
    widgetKeys = secrets.homepage;
    admin = config.preferences.user.name;
    mediaEnabled = lib.mkDefault media.enable;
    public = {
      enable = true;
      allowedNetworks = lib.mkDefault [];
    };
    minecraft = config.services.minecraft-servers;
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
      inputs.nix-minecraft.nixosModules.minecraft-servers
      inputs.sops-nix.nixosModules.default
      self.nixosModules.base
      self.nixosModules.deploy-rs-server
      ./_deploy.nix
      ./_operator.nix
      # self.nixosModules.general
      self.nixosModules.intel
      self.nixosModules.net
      self.nixosModules.nix
      self.nixosModules.sanctum
      self.nixosModules.sanctum-media-browsec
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
    features.deploy-rs.server = {
      authorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIqwq7Aq3n+AXuYS6IuSqCGGbA3NBJLd5vCziypDb1nH deploy@gru"
      ];
      lanNetworks = [homeLan.cidr];
    };
    users.users.operator.openssh.authorizedKeys.keys = [];
    users.users.${admin} = {
      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIELPJWLL9894I4Lp3j/BillsJsr1bWTsY12W7DwBpWd6"
      ];
      isNormalUser = true;
      description = "${admin}'s account";
      extraGroups = ["wheel"] ++ lib.optional config.networking.networkmanager.enable "networkmanager";
      # hashedPasswordFile = "/persist/passwd";
      # initialPassword = "12345";
    };

    boot.loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };

    environment = {
      sessionVariables.EDITOR = "kak";
      systemPackages = with pkgs; [
        ghostty.terminfo
        git
        jujutsu
        jjui
        kakoune
      ];
    };

    hardware = {
      bluetooth = {
        enable = true;
        powerOnBoot = false;
      };
      graphics.enable = true;
      nvidia = {
        open = false;
        package = config.boot.kernelPackages.nvidiaPackages.production;
        nvidiaSettings = true;
        prime = {
          offload = {
            enable = true;
            enableOffloadCmd = true;
          };
          sync.enable = false;
          intelBusId = "PCI:0:2:0";
          nvidiaBusId = "PCI:1:0:0";
        };
      };
    };

    services.tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = "none";
      # Tailscale SSH intercepts port 22 before OpenSSH can enforce the deploy key and source limits.
      extraSetFlags = ["--ssh=false" "--accept-dns=false"];
    };

    # Unattended recovery: reboot on kernel panic and when PID 1 stops
    # feeding the hardware watchdog (the host is only reachable remotely).
    boot.kernel.sysctl."kernel.panic" = 10;
    systemd.settings.Manager = {
      RuntimeWatchdogSec = "30s";
      RebootWatchdogSec = "5min";
    };

    networking = {
      networkmanager.enable = true;
      firewall = {
        enable = true;
        allowedTCPPorts = [1234];
        allowedUDPPorts = [500 4500 1701];
        trustedInterfaces = lib.optional config.services.tailscale.enable config.services.tailscale.interfaceName;
        checkReversePath = "loose";
      };
      interfaces = {
        ${lan}.useDHCP = true;
        wlan0.useDHCP = false;
      };
    };

    nixpkgs.overlays = [inputs.nix-minecraft.overlay];

    sops = {
      defaultSopsFile = secrets.file;
      defaultSopsFormat = "yaml";
      secrets = lib.mkIf widgets (lib.genAttrs (map (key: "homepage/${key}") widgetKeys) (_: {
        restartUnits = ["homepage-dashboard.service"];
      }));
      age.keyFile = "${config.users.users.${admin}.home}/.config/sops/age/keys.txt";
    };

    systemd.services.homepage-dashboard = lib.mkIf homepage.enable {
      environment =
        {
          HOSTNAME = "127.0.0.1";
        }
        // lib.optionalAttrs widgets (lib.listToAttrs (map (key: lib.nameValuePair "HOMEPAGE_FILE_${key}" "%d/${key}") widgetKeys));
      serviceConfig.LoadCredential = lib.optionals widgets (map (key: "${key}:${config.sops.secrets."homepage/${key}".path}") widgetKeys);
    };

    services = {
      glances.extraArgs = lib.mkIf homepage.enable ["--webserver" "--bind" "127.0.0.1"];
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
        fileSystems = [volumes.media];
        interval = "Sun *-*-01..07 04:00:00";
      };
      flaresolverr.enable = mediaEnabled;
      openvpn.servers.somevpn = {
        config = "config /root/nixos/openvpn/be.ovpn";
        autoStart = false;
      };
      xserver.videoDrivers = ["nvidia"];
      logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandleLidSwitchDocked = "ignore";
        HandleLidSwitchExternalPower = "ignore";
        HandlePowerKey = "ignore";
        HandleSuspendKey = "ignore";
        IdleAction = "ignore";
      };
      minecraft-servers = {
        enable = true;
        eula = true;
        openFirewall = true;
        servers.minecraft-server = {
          enable = true;
          package = pkgs.vanillaServers.vanilla-1_21;
          serverProperties = {
            gamemode = "survival";
            difficulty = "hard";
            simulation-distance = 32;
          };
          jvmOpts = "-Xmx6G -Xms2G";
        };
      };
    };

    systemd = {
      sleep.settings.Sleep = {
        AllowSuspend = "no";
        AllowHibernation = "no";
        AllowHybridSleep = "no";
        AllowSuspendThenHibernate = "no";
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
      media.mediaDir = volumes.media;
      media.jellyfinAdmin = admin;
      tcpPorts.minecraft =
        lib.optionals minecraft.enable (lib.mapAttrsToList (_: server: server.serverProperties.server-port or 25565)
          (lib.filterAttrs (_: server: server.enable) minecraft.servers));
      jellystat.enable = mediaEnabled;
      scrutiny.enable = true;
      uptime-kuma.enable = true;
      media.backup = {
        enable = true;
        mountPoint = volumes.backups;
      };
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
        authorizedKeys = [];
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
        networkInterface = lan;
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
