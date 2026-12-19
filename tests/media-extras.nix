{self, ...}: {
  perSystem = {pkgs, ...}: let
    music = import ../nixos/features/sanctum/media/_music-settings.nix {
      sanctum.media = {
        mediaDir = "/srv/fixture";
        musicFetch = {
          maxAlbums = 5;
          maxTracks = 20;
          reserveGiB = 100;
          qbittorrentPort = 18896;
          peerPort = 48997;
          soulseekPort = 15048;
        };
      };
      nixflix.prowlarr.config.hostConfig.port = 19696;
      nixflix.lidarr.config.hostConfig.port = 18686;
    };
    monitors = import ../nixos/features/sanctum/uptime-kuma/_monitors.nix self.nixosConfigurations.tai-lung.config;
  in {
    checks.tai-lung-music-fetch =
      pkgs.runCommand "tai-lung-music-fetch" {
        MUSIC_FETCH_CONFIG = pkgs.writeText "music-fetch-test.json" (builtins.toJSON music);
      } ''
        ${pkgs.python3.withPackages (ps: [ps.fastbencode ps.requests ps.mutagen])}/bin/python3 -I -B ${./music-fetch.py} ${../nixos/features/sanctum/media/music-fetch.py} ${pkgs.qbittorrent-nox}/bin/qbittorrent-nox ${pkgs.slskd}/bin/slskd
        touch "$out"
      '';
    checks.tai-lung-yandex-music = pkgs.runCommand "tai-lung-yandex-music" {} ''
      ${import ../nixos/features/sanctum/media/_yandex-python.nix pkgs}/bin/python3 -I -B ${./yandex-music.py} ${../nixos/features/sanctum/media/yandex-music.py}
      touch "$out"
    '';
    checks.tai-lung-kuma = assert builtins.length (builtins.attrNames monitors.checks) == 13;
    assert monitors.label == "Tai Lung";
      pkgs.runCommand "tai-lung-kuma" {
        KUMA_MONITORS = pkgs.writeText "kuma-monitors.json" (builtins.toJSON (monitors // {port = "3001";}));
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
