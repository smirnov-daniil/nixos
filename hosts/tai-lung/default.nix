{
  profiles.system.enable = true;
  custom-hardware.intelgpu.enable = true;
  services = {
    tailscale.enable = true;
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
