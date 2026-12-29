{self, ...}: {
  flake.modules.nixos.vm = {
    config,
    lib,
    ...
  }: let
    cfg = config.features.vm;
    inherit (config.virtualisation.incus) enable;
    bridgePorts = [53 67];
  in {
    imports = [self.modules.nixos.user-account];
    options.access.incusAdmin = lib.mkEnableOption "Incus administration for the primary user";
    options.features.vm = {
      adminUser = lib.mkOption {
        type = lib.types.nullOr lib.types.nonEmptyStr;
        default = null;
      };
      bridgeName = lib.mkOption {
        type = lib.types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_.-]{0,14}";
        default = "incusbr0";
      };
      storagePool = lib.mkOption {
        type = lib.types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_.-]*";
        default = "default";
      };
    };

    config = {
      features.vm.adminUser = lib.mkIf config.access.incusAdmin config.features.user-account.name;
      assertions = [
        {
          assertion = !config.access.incusAdmin || enable;
          message = "access.incusAdmin requires Incus.";
        }
        {
          assertion = !enable || cfg.adminUser == null || (config.users.users.${cfg.adminUser}.isNormalUser or false);
          message = "features.vm.adminUser must refer to an existing user account.";
        }
      ];

      users.users = lib.mkIf (enable && cfg.adminUser != null) {
        ${cfg.adminUser}.extraGroups = ["incus-admin"];
      };

      networking.nftables.enable = lib.mkIf enable (lib.mkDefault true);

      virtualisation.incus = {
        preseed = lib.mkIf enable {
          networks = [
            {
              config = {
                "ipv4.address" = "10.0.100.1/24";
                "ipv4.nat" = "true";
              };
              name = cfg.bridgeName;
              type = "bridge";
            }
          ];
          profiles = [
            {
              devices = {
                eth0 = {
                  name = "eth0";
                  network = cfg.bridgeName;
                  type = "nic";
                };
                root = {
                  path = "/";
                  pool = cfg.storagePool;
                  size = "35GiB";
                  type = "disk";
                };
              };
              name = "default";
            }
          ];
          storage_pools = [
            {
              config = {
                source = "/var/lib/incus/storage-pools/${cfg.storagePool}";
              };
              driver = "dir";
              name = cfg.storagePool;
            }
          ];
        };
      };
      networking.firewall.interfaces = lib.mkIf enable {
        ${cfg.bridgeName} = {
          allowedTCPPorts = bridgePorts;
          allowedUDPPorts = bridgePorts;
        };
      };
      # OR, the entire interface can be trusted.
      # networking.firewall.trustedInterfaces = [ "incusbr0" ];
    };
  };
}
