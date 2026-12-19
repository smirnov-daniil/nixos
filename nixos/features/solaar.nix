{self, ...}: {
  flake.nixosModules.solaar = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.solaar;
    rulesFile = pkgs.writeText "solaar-rules.yaml" cfg.rules;
    rulesPath = "%E/solaar/rules.yaml";
  in {
    imports = [self.nixosModules.preferences];

    options.features.solaar = {
      user = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = config.preferences.user.name;
        description = "Desktop account running Solaar when rules are managed.";
      };
      enable =
        lib.mkEnableOption "Solaar and udev access to Logitech Unifying/Bolt receivers";

      rules = lib.mkOption {
        type = lib.types.nullOr lib.types.lines;
        default = null;
        description = ''
          Rules for the selected user's Solaar service. The service sees a
          read-only file and leaves existing personal rules on disk.
        '';
      };
    };

    # Solaar from systemPackages alone cannot open the receiver's root-only
    # /dev/hidraw* nodes; programs.solaar also enables
    # hardware.logitech.wireless, which installs the uaccess udev rules.
    config = lib.mkIf cfg.enable {
      programs.solaar = {
        enable = true;
        # Rules only run while Solaar is running: start it with the session.
        userService.enable = true;
      };

      assertions = [
        {
          assertion = cfg.rules == null || (config.users.users.${cfg.user}.isNormalUser or false);
          message = "features.solaar.user must name a declared desktop user when rules are managed.";
        }
      ];
      systemd.user.services = lib.mkIf (cfg.rules != null) {
        solaar = {
          unitConfig.ConditionUser = cfg.user;
          serviceConfig.BindReadOnlyPaths = ["${rulesFile}:${rulesPath}"];
        };
        solaar-rules = {
          before = ["solaar.service"];
          requiredBy = ["solaar.service"];
          unitConfig = {
            ConditionUser = cfg.user;
            ConditionPathIsSymbolicLink = rulesPath;
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.findutils}/bin/find ${rulesPath} -maxdepth 0 -lname ${builtins.storeDir}/*-solaar-rules.yaml -xtype l -exec ${pkgs.coreutils}/bin/ln -sfnT ${rulesFile} {} +";
          };
        };
      };
    };
  };
}
