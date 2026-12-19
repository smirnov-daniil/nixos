{self, ...}: {
  flake.nixosModules.rex-session = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.rex-session;
    inherit (cfg) package user;
  in {
    options.features.rex-session = {
      enable = lib.mkEnableOption "a persistent personal Rex server";
      user = lib.mkOption {type = lib.types.nonEmptyStr;};
      package = lib.mkOption {
        type = lib.types.package;
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.rex;
      };
    };

    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.users.users.${user}.isNormalUser;
          message = "features.rex-session.user must name an existing normal account.";
        }
      ];
      environment.systemPackages = [package];
      users.users.${user}.linger = true;
      systemd.user.services.rex = {
        description = "Personal Rex server";
        wantedBy = ["default.target"];
        unitConfig.ConditionUser = user;
        restartIfChanged = false;
        environment = {
          TERMINFO_DIRS = "${package}/share/terminfo:";
          REX_CGROUP_DELEGATED = "1";
        };
        serviceConfig = {
          Type = "notify";
          ExecStart = "${package}/bin/rex server run";
          Restart = "always";
          RestartSec = "5s";
          KillMode = "mixed";
          OOMPolicy = "continue";
          Delegate = true;
          DelegateSubgroup = "server";
        };
      };
    };
  };
}
