{
  pkgs,
  trackfs,
  fixture,
  self,
  nixosSystem,
}: let
  media = ../../../nixos/features/sanctum/media;
  library = "/srv/music";
  downloads = "/srv/downloads";
  catalogs = "/srv/catalogs";
  folder = "Test Images";
  machine = strict: {
    lib,
    pkgs,
    utils,
    ...
  }: let
    wrap = configureApplications: package: let
      node = nixosSystem {
        system = pkgs.stdenv.hostPlatform.system;
        modules = [
          self.nixosModules.sanctum
          self.nixosModules.sanctum-media
          ../../_media-fixture.nix
          {
            system.stateVersion = "25.05";
            sanctum.domain = "example.org";
            sanctum.media.mediaDir = "/srv";
            sanctum.media.configureApplications = configureApplications;
            sanctum.media.trackfs = {
              enable = true;
              inherit folder;
              strictLidarr = lib.mkIf (!strict) false;
            };
            nixflix.lidarr.package = package;
          }
        ];
      };
      wrapped = node.config.nixflix.lidarr.package;
      exec = node.config.systemd.services.lidarr.serviceConfig.ExecStart;
    in
      assert lib.hasInfix (builtins.unsafeDiscardStringContext (lib.getExe wrapped)) (exec.text or exec); {
        inherit wrapped exec;
        inherit (node.config.sanctum.media.trackfs) strictLidarr folder;
        inherit (node.config.nixflix.lidarr) dataDir;
      };
    app = wrap false probe;
    probe = pkgs.writeShellScriptBin "Lidarr" ''
      set -eu
      if [ "$1" = check-start ]; then
        exec ${pkgs.coreutils}/bin/touch /srv/music/Artist/Album/fallback
      fi
      cd /srv/music
      touch Artist/Neighbor/test
      if test -f /srv/catalogs/second.json; then
        test -f 'Artist/Second/01 Original.flac'
        ! touch Artist/Second/write || exit 1
      else
        touch Artist/Second/write
      fi
      if ! test -d '${folder}/wavpack'; then
        touch Artist/Album/write
        echo originals > /srv/result
      elif test -f 'Artist/Album/01 Original.flac'; then
        ! touch Artist/Album/write || exit 1
        test -z "$(ls '${folder}/wavpack')"
        ${pkgs.diffutils}/bin/cmp 'Artist/Album/01 Original.flac' '/run/trackfs/view/Artist/Album/01 Original.flac'
        echo protected > /srv/result
      else
        touch Artist/Album/write
        test "$(ls '${folder}/wavpack' | wc -l)" = 2
        echo writable > /srv/result
      fi
      exec ${lib.getExe pkgs.lidarr} "$@"
    '';
  in {
    imports = [
      (import (media + "/_trackfs-runtime.nix") {
        inherit lib pkgs utils library downloads catalogs trackfs;
        setup = "fixture.service";
        requiredPaths = [library downloads];
        mount = "/run/trackfs/view";
        ready = "/run/trackfs/ready";
        inherit (app) strictLidarr folder;
      })
    ];
    users.groups.media = {};
    systemd.services.fixture = {
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        mkdir -p /srv/music/Artist/{Album,Neighbor,Second} /srv/downloads /srv/catalogs
        cp -r ${fixture}/wavpack /srv/downloads/
        touch /srv/result
        chown -R lidarr:media /srv/music /srv/result
      '';
    };
    services.lidarr = {
      enable = true;
      group = "media";
      dataDir = app.dataDir;
    };
    systemd.services.lidarr.serviceConfig = {
      ExecStart = lib.mkForce app.exec;
      ProtectSystem = "strict";
      ReadWritePaths = ["/srv/music" "/srv/result" app.dataDir];
      Restart = lib.mkForce "no";
    };
    environment.systemPackages = [pkgs.flac (wrap true (pkgs.writeShellScriptBin "Lidarr" "${pkgs.coreutils}/bin/touch /srv/music/Artist/Album/fallback")).wrapped];
    environment.etc."strict-test".source = lib.getExe app.wrapped;
    virtualisation.memorySize = 2048;
  };
in
  pkgs.testers.runNixOSTest {
    name = "trackfs";
    qemu.forceAccel = true;
    nodes.machine = machine true;
    nodes.relaxed = machine false;
    testScript = ''
      machine.start()
      def check(mode, node=machine):
          node.wait_until_succeeds(f"grep -qx {mode} /srv/result", timeout=30)
          node.wait_for_open_port(8686, timeout=50)
          node.succeed("test ! -e '/srv/music/Artist/Album/01 Original.flac'")
      def refresh():
          machine.succeed("truncate -s0 /srv/result; systemctl restart trackfs lidarr")
      check("writable")
      machine.succeed("cp ${fixture}/album.json /srv/catalogs/unknown.json; cp -r ${fixture}/wavpack /srv/downloads/second; ${pkgs.jq}/bin/jq '.album=\"Artist/Second\" | .image=\"second/disc.wv\"' ${fixture}/album.json >/srv/catalogs/second.json")
      refresh()
      check("protected")
      machine.succeed("flac -sdc '/run/trackfs/view/Artist/Album/01 Original.flac' > /tmp/view; flac -sdc '${fixture}/moved/01 Original.flac' > /tmp/original; cmp /tmp/view /tmp/original")
      machine.succeed("rm /srv/catalogs/unknown.json")
      refresh()
      check("writable")
      machine.succeed("rm /srv/catalogs/second.json; echo broken >/srv/catalogs/error.json")
      refresh()
      machine.wait_until_succeeds("systemctl is-failed lidarr", timeout=20)
      machine.succeed("rm /srv/catalogs/error.json; cp ${fixture}/album.json /srv/catalogs/unknown.json")
      refresh()
      check("protected")
      fallback = "systemd-run --wait --collect -p User=lidarr -p Group=media"
      machine.fail(f"{fallback} -p RestrictNamespaces=yes /etc/strict-test check-start")
      machine.succeed("test ! -e /srv/music/Artist/Album/fallback")
      machine.succeed("systemctl stop trackfs")
      machine.fail("systemctl is-active lidarr")
      relaxed.start()
      check("writable", relaxed)
      relaxed.succeed("cp ${fixture}/album.json /srv/catalogs/unknown.json; echo bad >/srv/catalogs/bad.json; truncate -s0 /srv/result; systemctl restart trackfs lidarr")
      check("protected", relaxed)
      relaxed.fail(f"{fallback} /run/current-system/sw/bin/Lidarr")
      relaxed.succeed(f"{fallback} -p RestrictNamespaces=yes /run/current-system/sw/bin/Lidarr")
      relaxed.succeed("rm /srv/music/Artist/Album/fallback; systemctl stop lidarr trackfs; mkdir -p '/srv/music/${folder}'; touch '/srv/music/${folder}/conflict'; truncate -s0 /srv/result; timeout 15 systemctl start lidarr")
      check("originals", relaxed)
      invocation = relaxed.succeed("systemctl show -p InvocationID --value lidarr").strip()
      relaxed.wait_until_succeeds("test $(systemctl show -p NRestarts --value trackfs) -ge 3", timeout=30)
      assert invocation == relaxed.succeed("systemctl show -p InvocationID --value lidarr").strip()
      relaxed.succeed("curl -fsS http://localhost:8686/ping")
      relaxed.succeed("test -f '/srv/music/${folder}/conflict'; journalctl -u trackfs | grep -F 'CUE folder name already in use'")
    '';
  }
