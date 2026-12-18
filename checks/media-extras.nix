{...}: {
  perSystem = {pkgs, ...}: {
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
