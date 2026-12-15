{
  sanctum.media = {
    enable = true;
    jellyfinAdmin = "fixture-admin";
    resumeStorage = "Legacy";
    uids = {
      sonarr = 274;
      radarr = 275;
      lidarr = 306;
      qbittorrent = 989;
      jellyfin = 990;
      bazarr = 991;
    };
    gids.media = 987;
  };
  sops = {
    age.keyFile = "/run/fixture/age-key";
    defaultSopsFile = "/run/fixture/media.json";
    defaultSopsFormat = "json";
    validateSopsFiles = false;
    useSystemdActivation = true;
  };
}
