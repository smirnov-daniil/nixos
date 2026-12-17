{
  config,
  lib,
  ...
}: let
  inherit (config.sanctum.media) stateDir mediaDir;
in {
  sanctum.updaterr = let
    peer = app: {
      inherit (app) dataDir;
      inherit (app.config.hostConfig) port;
    };
  in {
    enable = true;
    inherit mediaDir;
    autoDownload = true;
    minSeeders = 3;
    maxMovieGiB = 20;
    maxEpisodeGiB = 5;
    radarr = peer config.nixflix.radarr;
    sonarr = peer config.nixflix.sonarr;
    qbitPort = config.nixflix.torrentClients.qbittorrent.webuiPort;
    encryptedLogin = "${stateDir}/.updaterr-qbit.cred";
  };
  systemd.services.updaterr = {
    unitConfig.ConditionPathExists = lib.mkAfter ["${stateDir}/.enabled"];
    requires = ["nixflix-setup-dirs.service"];
    after = ["nixflix-setup-dirs.service"];
  };
}
