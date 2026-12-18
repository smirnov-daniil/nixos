{...}: {
  perSystem = {pkgs, ...}: {
    checks.tai-lung-music-fetch = pkgs.runCommand "tai-lung-music-fetch" {} ''
      ${pkgs.python3.withPackages (ps: [ps.fastbencode ps.requests ps.mutagen])}/bin/python3 -I -B ${./music-fetch.py} ${../hosts/tai-lung/media/music-fetch.py} ${pkgs.qbittorrent-nox}/bin/qbittorrent-nox ${pkgs.slskd}/bin/slskd
      touch "$out"
    '';
    checks.tai-lung-yandex-music = pkgs.runCommand "tai-lung-yandex-music" {} ''
      ${import ../hosts/tai-lung/_yandex-python.nix pkgs}/bin/python3 -I -B ${./yandex-music.py} ${../hosts/tai-lung/media/yandex-music.py}
      touch "$out"
    '';
    checks.tai-lung-kuma = pkgs.runCommand "tai-lung-kuma" {} ''
      ${pkgs.python3}/bin/python3 -I -B ${./media-kuma.py} ${pkgs.uptime-kuma} ${pkgs.lib.getExe pkgs.nodejs} ${../hosts/tai-lung/media/kuma.js}
      touch "$out"
    '';
    checks.tai-lung-media-extras = pkgs.runCommand "tai-lung-media-extras" {} ''
      ${pkgs.python3}/bin/python3 -I -B ${./media-extras.py} ${../hosts/tai-lung/media/snapshot.py} ${../hosts/tai-lung/media/report.py} ${../hosts/tai-lung/media/arr-client.py} ${pkgs.lib.getExe pkgs.restic}
      touch "$out"
    '';
  };
}
