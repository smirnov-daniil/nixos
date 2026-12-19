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
    volumes = import ./_volumes.nix {inherit lib;};
  in {
    imports = [
      inputs.nix-minecraft.nixosModules.minecraft-servers
      inputs.sops-nix.nixosModules.default
      self.nixosModules.base
      self.nixosModules.deploy-rs-server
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
      user = config.preferences.user.name;
    };
    features.deploy-rs.server = {
      enable = true;
      user = config.preferences.user.name;
      authorizedKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIELPJWLL9894I4Lp3j/BillsJsr1bWTsY12W7DwBpWd6"
      ];
    };
    users.users.${config.preferences.user.name} = {
      isNormalUser = true;
      description = "${config.preferences.user.name}'s account";
      extraGroups = ["wheel" "networkmanager"];
      # hashedPasswordFile = "/persist/passwd";
      # initialPassword = "12345";
    };

    boot.loader = {
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };

    environment = {
      sessionVariables.EDITOR = "hx";
      systemPackages = with pkgs; [
        ghostty.terminfo
        git
        jujutsu
        jjui
        helix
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
      # Tailscale SSH: key-less login by tailnet identity, plus the browser
      # console in the Tailscale admin panel.
      extraSetFlags = ["--ssh" "--accept-dns=false"];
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
      wireless.iwd.enable = true;
      firewall = {
        enable = true;
        allowedTCPPorts = [22 1234 25565];
        allowedUDPPorts = [500 4500 1701];
        trustedInterfaces = ["tailscale0"];
        checkReversePath = "loose";
      };
      interfaces = {
        ${lan}.useDHCP = true;
        wlan0.useDHCP = false;
      };
    };

    nixpkgs.overlays = [inputs.nix-minecraft.overlay];

    sops = {
      defaultSopsFile = ./secrets/secrets.yaml;
      defaultSopsFormat = "yaml";
      age.keyFile = "/home/${config.preferences.user.name}/.config/sops/age/keys.txt";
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
        fileSystems = [config.sanctum.media.mediaDir];
        interval = "Sun *-*-01..07 04:00:00";
      };
      flaresolverr.enable = true;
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
      terminalUser = config.preferences.user.name;
      media.mediaDir = volumes.media;
      media.jellyfinAdmin = config.preferences.user.name;
      jellystat.enable = true;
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
        user = config.preferences.user.name;
      };
      media.musicFetch = {
        enable = true;
        albumUid = 951;
        soulUid = 952;
        allowedNetworks = ["192.168.31.1/32"];
        maxAlbums = 5;
        maxTracks = 20;
        reserveGiB = 100;
      };
      media.preferences = {
        applications = ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"];
        extraVideoLibraries = ["Сериалы" "Series"];
        flareSolverrIndexers = lib.optionals config.services.flaresolverr.enable ["rutracker" "noname"];
      };
      navidrome.enable = true;
      feishin.enable = true;
      media.browsec = {
        enable = true;
        operators = [config.preferences.user.name];
        noProxy = ["192.168.31.70"];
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
        enable = true;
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
      # Browser admin access; public for now, later restrict with
      # sanctum.services.{ttyd,cockpit}.allowedNetworks = ["100.64.0.0/10"].
      ttyd.enable = true;
      cockpit.enable = true;
      croc.enable = true;
      vaultwarden.enable = true;
      homepage = {
        enable = true;
        title = "My Sanctum Dashboard";
        networkInterface = lan;
        temperatureSensor = "Package id 0";
      };
      microbin.enable = true;
      skinem = {
        enable = true;
        secrets = {
          TELEGRAM_BOT_TOKEN = "skinem/bot-token";
          WEBHOOK_SECRET = "skinem/webhook-secret";
          TELEGRAM_GROUPS_SECRET = "skinem/groups-secret";
          TELEGRAM_LOGIN_CLIENT_SECRET = "skinem/login-client-secret";
          TELEGRAM_LOGIN_SUBJECT_SECRET = "skinem/login-subject-secret";
          PROVERKACHEKA_TOKEN = "skinem/proverkacheka-token";
        };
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
    security.acme.certs.${config.sanctum.domain}.extraLegoRenewFlags = ["--ari-disable"];
  };
}
