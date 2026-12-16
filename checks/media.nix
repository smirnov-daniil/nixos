{
  inputs,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: {
    checks.sanctum-media-invariants = assert import ./_media-invariants.nix {
      inherit self system;
      inherit (inputs.nixpkgs) lib;
    };
      pkgs.runCommand "sanctum-media-invariants" {} "touch $out";
    checks.sanctum-media-vm = pkgs.testers.runNixOSTest {
      name = "sanctum-media";
      qemu.forceAccel = true;
      node.pkgsReadOnly = false;
      nodes.machine = {
        config,
        pkgs,
        lib,
        ...
      }: let
        fixture = pkgs.writeText "media-fixture.json" (builtins.toJSON {
          media =
            lib.genAttrs ["sonarr" "radarr" "lidarr" "prowlarr" "jellyfin" "seerr"] (n: {
              api = builtins.substring 0 32 (builtins.hashString "sha256" "test-${n}");
              username = "fixture-admin";
              password = "fixture-only-test";
            })
            // {
              qbittorrent = {
                username = "fixture";
                password = "adminadmin";
                pbkdf2 = "@ByteArray(6DIf26VOpTCYbgNiO6DAFQ==:e6241eaAWGzRotQZvVA5/up9fj5wwSAThLgXI2lVMsYTu1StUgX9MgmElU3Sa/M8fs+zqwZv9URiUOObjqJGNw==)";
              };
            };
        });
      in {
        imports = [self.nixosModules.sanctum-media ./_media-fixture.nix];
        nixpkgs.config.allowUnfree = true;
        system.stateVersion = "25.05";
        networking.useDHCP = false;
        virtualisation = {
          cores = 4;
          memorySize = 6144;
          diskSize = 4096;
          restrictNetwork = true;
          vlans = [];
          qemu.networkingOptions = lib.mkForce ["-nic none"];
          emptyDiskImages = [1024];
          fileSystems."/mnt/data" = {
            device = "/dev/vdb";
            fsType = "btrfs";
            autoFormat = true;
          };
        };
        environment.systemPackages = [pkgs.btrfs-progs pkgs.python3];
        environment.etc."media-api.py".source = ./media-api.py;
        sanctum.media.mode = lib.mkDefault "fresh";
        specialisation = {
          adopt.configuration.sanctum.media.mode = "adopt";
          cutover.configuration.imports = [(import ../hosts/tai-lung/_media.nix {review = true;})];
          normal.configuration.imports = [(import ../hosts/tai-lung/_media.nix {review = false;})];
          managed.configuration.sanctum.media = {
            mode = "managed";
            legacyDownloads = false;
            approved = ["lidarr-config" "lidarr-downloadclients" "lidarr-mediamanagement"];
          };
        };
        systemd.services = {
          sops-install-secrets = lib.mkIf (!config.sanctum.media.restoredCredentials) {
            preStart = ''
              set -eu
              mkdir -p /run/fixture
              if ! test -e /run/fixture/age-key; then
                ${pkgs.age}/bin/age-keygen -o /run/fixture/age-key
              fi
              recipient=$(${pkgs.age}/bin/age-keygen -y /run/fixture/age-key)
              ${pkgs.sops}/bin/sops encrypt --age "$recipient" ${fixture} > /run/fixture/media.json
            '';
          };
          media-fixture = {
            requires = ["mnt-data.mount" "systemd-tmpfiles-setup.service"];
            after = ["mnt-data.mount" "systemd-tmpfiles-setup.service"];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
            };
            path = [pkgs.btrfs-progs pkgs.util-linux];
            script = ''
              set -eu
              mkdir -p /srv/media /srv/qbittorrent
              for name in media qbittorrent; do
                if ! test -d /mnt/data/$name; then btrfs subvolume create /mnt/data/$name; fi
                mount -t btrfs -o subvol=$name /dev/vdb /srv/$name
              done
              if ! test -f /var/lib/sanctum-media/.restore-verified; then
                install -m 0600 /dev/null /var/lib/sanctum-media/.fresh-approved
              fi
            '';
          };
          nixflix-setup-dirs = {
            requires = ["media-fixture.service"];
            after = ["media-fixture.service"];
          };
        };
      };
      testScript = builtins.readFile ./media-vm.py;
    };
  };
}
