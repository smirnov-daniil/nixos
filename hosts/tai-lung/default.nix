{
  profiles.system.enable = true;
  custom-hardware.intelgpu.enable = true;
  preferences.user.name = "server";
  features.user-account.enable = true;
  access = {
    wheel = true;
    deployFrom = ["lan" "mesh"];
    deployActivationOnly = true;
    operatorUnits = true;
    sshKeys = {
      admin = ["server"];
      deploy = ["deploy"];
      operator = [];
      git = [];
    };
  };
  server.lan = "enp3s0";
  server.minecraftVersion = "1_21";

  # Unattended recovery: reboot on kernel panic and when PID 1 stops
  # feeding the hardware watchdog (the host is only reachable remotely).
  boot.kernel.sysctl."kernel.panic" = 10;
  systemd.settings.Manager = {
    RuntimeWatchdogSec = "30s";
    RebootWatchdogSec = "5min";
  };
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchDocked = "ignore";
    HandleLidSwitchExternalPower = "ignore";
    HandlePowerKey = "ignore";
    HandleSuspendKey = "ignore";
    IdleAction = "ignore";
  };
  systemd.sleep.settings.Sleep = {
    AllowSuspend = "no";
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };
  features.rex-session.enable = true;
  features.mesh.trustInterface = true;

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };
  networking = {
    firewall = {
      enable = true;
      allowedTCPPorts = [1234];
      allowedUDPPorts = [500 4500 1701];
      checkReversePath = "loose";
    };
    interfaces.wlan0.useDHCP = false;
  };
  zramSwap = {
    enable = true;
    algorithm = "lz4";
    memoryPercent = 100;
    priority = 999;
  };

  services = {
    tailscale = {
      enable = true;
      openFirewall = true;
      useRoutingFeatures = "none";
      extraSetFlags = ["--ssh=false" "--accept-dns=false"];
    };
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
    browsec-headless = {
      country = "de";
      auth.sourceCountry = "ru";
    };
    recyclarr.schedule = "Sun *-*-* 05:15:00";
    btrfs.autoScrub = {
      enable = true;
      interval = "Sun *-*-01..07 04:00:00";
    };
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
    cockpit.enable = true;
    croc.enable = true;
    vaultwarden.enable = true;
    microbin.enable = true;
    skinem = {
      enable = true;
      environment = {
        SKINEM_TELEGRAM_GROUPS = "1";
        TELEGRAM_LOGIN_CLIENT_ID = "7528531098";
      };
    };
    homepage = {
      enable = true;
      temperatureSensor = "Package id 0";
      overview = {
        enable = true;
        mediaWidgets = false;
      };
    };
  };
  sanctum.git = {
    enable = true;
    repositories = ["nixos" "pecunia" "tributum" "browsec-headless"];
  };
  sanctum.pecunia = {
    enable = true;
    api.enable = true;
    bot.enable = true;
  };
  sanctum.updaterr = {
    autoDownload = true;
    addGoblinTrack = true;
    minSeeders = 3;
    maxMovieGiB = 20;
    maxEpisodeGiB = 5;
  };
  sanctum.media = {
    enable = true;
    configureApplications = false;
    uids = {
      sonarr = 274;
      radarr = 275;
      lidarr = 306;
      qbittorrent = 989;
      jellyfin = 990;
      bazarr = 991;
      prowlarr = 293;
      seerr = 262;
    };
    gids = {
      media = 987;
      prowlarr = 287;
      seerr = 250;
    };
    trackfs.enable = true;
    prowlarr.indexers = {
      noname = ["NoNaMe Club" "NoNaMe ClubL" "NNM-Club"];
      rutracker = ["RuTracker" "RuTracker.org"];
    };
    prowlarr.flareSolverrIndexers = ["noname" "rutracker"];
    backup.enable = true;
    beets.enable = true;
    report.enable = true;
    recyclarr = {
      enable = true;
      instancePrefix = "tai";
      profileName = "Tai Lung 1080p";
      profiles = {
        radarr = "0896c29d74de619df168d23b98104b22";
        sonarr = "9d142234e45d6143785ac55f5a9e8dc9";
      };
    };
    unpackerr.enable = true;
    yandexMusic.enable = true;
    musicFetch = {
      albumIndexers = ["noname" "rutracker"];
      albumUid = 951;
      soulUid = 952;
      maxAlbums = 5;
      maxTracks = 20;
      reserveGiB = 100;
    };
    preferences = {
      applications = ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"];
      extraVideoLibraries = ["Сериалы" "Series"];
    };
  };
  system.stateVersion = "25.05";
}
