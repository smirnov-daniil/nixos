{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages.sanctum-music) python;
    music = import ../nixos/features/sanctum/media/_music-settings.nix {
      inherit pkgs;
      inherit (pkgs) lib;
      config.sanctum.media = {
        mediaDir = "/srv/fixture";
        prowlarr.indexers = {
          noname = ["NoNaMe Club" "NoNaMe ClubL"];
          rutracker = ["RuTracker" "RuTracker.org"];
        };
        musicFetch = {
          maxAlbums = 5;
          albumIndexers = ["noname" "rutracker"];
          maxLikesAgeHours = 8;
          maxTracks = 20;
          minAlbumTracks = 5;
          search.album = {
            perRun = 3;
            total = 35;
            maxMiB = 2048;
          };
          search.song = {
            perRun = 4;
            total = 72;
            maxMiB = 125;
          };
          reserveGiB = 100;
          qbittorrentPort = 18896;
          peerPort = 48997;
          soulseekPort = 15048;
          soulseekPeerPort = 15300;
        };
      };
      config.nixflix.prowlarr.config.apiVersion = "v1";
      config.nixflix.lidarr.config.apiVersion = "v1";
      config.nixflix.prowlarr.config.hostConfig.port = 19696;
      config.nixflix.lidarr.config.hostConfig.port = 18686;
    };
    monitors = import ../nixos/features/sanctum/uptime-kuma/_monitors.nix {
      sanctum = {
        displayName = "Fixture";
        services = {
          navidrome = {
            enable = true;
            port = 14533;
          };
          qbittorrent = {
            enable = true;
            port = 18081;
          };
          radarr.enable = false;
        };
      };
      services.uptime-kuma.settings.PORT = "13001";
      services.scrutiny.enable = false;
    };
  in {
    checks.tai-lung-music-fetch =
      pkgs.runCommand "tai-lung-music-fetch" {
        nativeBuildInputs = [pkgs.flac];
        MUSIC_FETCH_CONFIG = pkgs.writeText "music-fetch-test.json" (builtins.toJSON music.worker);
        MUSIC_CLIENTS = pkgs.writeText "music-clients-test.json" (builtins.toJSON music.clients);
        MUSIC_COMMAND = "${self'.packages.sanctum-music}/bin/sanctum-fetch";
      } ''
        ${python}/bin/python3 -I -B ${./music-fetch.py} sanctum_music.fetch ${pkgs.qbittorrent-nox}/bin/qbittorrent-nox ${pkgs.slskd}/bin/slskd
        touch "$out"
      '';
    checks.tai-lung-yandex-music = pkgs.runCommand "tai-lung-yandex-music" {} ''
      ${python}/bin/python3 -I -B ${./yandex-music.py} sanctum_music.likes
      touch "$out"
    '';
    checks.tai-lung-kuma = assert monitors.checks.radarr == null;
    assert monitors.checks.navidrome.url == "http://127.0.0.1:14533/ping";
    assert monitors.checks.qbittorrent.port == 18081;
      pkgs.runCommand "tai-lung-kuma" {
        KUMA_MONITORS = pkgs.writeText "kuma-monitors.json" (builtins.toJSON monitors);
      } ''
        ${pkgs.python3}/bin/python3 -I -B ${./media-kuma.py} ${pkgs.uptime-kuma} ${pkgs.lib.getExe pkgs.nodejs} ${../nixos/features/sanctum/uptime-kuma/kuma.js}
        touch "$out"
      '';
    checks.tai-lung-media-extras = pkgs.runCommand "tai-lung-media-extras" {} ''
      ${pkgs.python3}/bin/python3 -I -B ${./media-extras.py} ${../nixos/features/sanctum/media/snapshot.py} ${../nixos/features/sanctum/media/report.py} ${../nixos/features/sanctum/media/arr-client.py} ${pkgs.lib.getExe pkgs.restic}
      touch "$out"
    '';
  };
}
