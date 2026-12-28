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
        layout = import ../nixos/features/sanctum/media/_layout.nix {inherit config lib;};
        inherit (config.sanctum.media) mediaDir stateDir jellyfinAdmin;
        accounts = {
          media =
            lib.genAttrs (layout.arr ++ ["jellyfin" "seerr"]) (n: {
              api = builtins.substring 0 32 (builtins.hashString "sha256" "test-${n}");
              username = jellyfinAdmin;
              password = "fixture-only-test";
            })
            // {
              qbittorrent = {
                username = "fixture";
                password = "adminadmin";
                pbkdf2 = "@ByteArray(6DIf26VOpTCYbgNiO6DAFQ==:e6241eaAWGzRotQZvVA5/up9fj5wwSAThLgXI2lVMsYTu1StUgX9MgmElU3Sa/M8fs+zqwZv9URiUOObjqJGNw==)";
              };
            };
        };
        fixture = pkgs.writeText "media-fixture.json" (builtins.toJSON accounts);
      in {
        imports = [self.nixosModules.sanctum-media self.nixosModules.sanctum-jellystat ./_media-fixture.nix];
        services.postgresql.settings.port = 15432;
        sanctum.jellystat = {
          enable = true;
          port = 13003;
        };
        nixpkgs.config.allowUnfree = true;
        sanctum.media = {
          mediaDir = "/srv/fixture-media";
          subvolume = "fixture-store";
          stateDir = "/var/lib/fixture-media";
        };
        nixflix = {
          sonarr.config.hostConfig.port = 18989;
          radarr.config.hostConfig.port = 17878;
          lidarr.config.hostConfig.port = 18686;
          prowlarr.config.hostConfig.port = 19696;
          jellyfin.network.internalHttpPort = 18096;
          seerr.port = 15055;
          torrentClients.qbittorrent.webuiPort = 18888;
        };
        services.bazarr.settings.general.port = 16767;
        environment.etc."fixture-layout.json".text = builtins.toJSON {
          inherit mediaDir stateDir jellyfinAdmin;
          inherit (config.sanctum.media) subvolume;
          inherit (layout) setup torrent;
          jellystat = config.sanctum.jellystat.port;
          postgres = config.services.postgresql.settings.port;
          xmlCredentials = layout.xmlCredentials layout.arr;
          ports = lib.genAttrs layout.daemons (name: config.sanctum.services.${layout.alias name}.port);
        };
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
        environment.etc."fixture-webui".text = ''
          WebUI\Username=${accounts.media.qbittorrent.username}
          WebUI\Password_PBKDF2=${accounts.media.qbittorrent.pbkdf2}
        '';
        specialisation = let
          existing = {
            imports = [../hosts/tai-lung/_media.nix];
            services.flaresolverr.enable = true;
            systemd.services.flaresolverr.wantedBy = lib.mkForce [];
            sanctum.media.preferences.applications = ["bazarr" "jellyfin" "lidarr" "radarr" "seerr" "sonarr"];
            sanctum.media.prowlarr = {
              indexers.fixture = ["Fixture"];
              flareSolverrIndexers = ["fixture"];
            };
          };
        in {
          tai-lung.configuration = existing;
          incompatible.configuration = {
            imports = [existing];
            nixflix.radarr.config.hostConfig.port = lib.mkForce 23787;
          };
        };
        systemd.services = {
          sops-install-secrets = lib.mkIf config.sanctum.media.configureApplications {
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
              mkdir -p ${mediaDir}
              if ! test -d /mnt/data/${config.sanctum.media.subvolume}; then btrfs subvolume create /mnt/data/${config.sanctum.media.subvolume}; fi
              mount -t btrfs -o subvol=${config.sanctum.media.subvolume} /dev/vdb ${mediaDir}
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
