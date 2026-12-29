{...}: {
  flake.modules.nixos.always-on = {
    config,
    lib,
    ...
  }: {
    options.profiles.alwaysOn.enable = lib.mkEnableOption "unattended recovery and continuous operation";
    config = lib.mkIf config.profiles.alwaysOn.enable {
      boot.kernel.sysctl."kernel.panic" = lib.mkDefault 10;
      systemd.settings.Manager = {
        RuntimeWatchdogSec = lib.mkDefault "30s";
        RebootWatchdogSec = lib.mkDefault "5min";
      };
      services.logind.settings.Login = {
        HandleLidSwitch = lib.mkDefault "ignore";
        HandleLidSwitchDocked = lib.mkDefault "ignore";
        HandleLidSwitchExternalPower = lib.mkDefault "ignore";
        HandlePowerKey = lib.mkDefault "ignore";
        HandleSuspendKey = lib.mkDefault "ignore";
        IdleAction = lib.mkDefault "ignore";
      };
      systemd.sleep.settings.Sleep = {
        AllowSuspend = lib.mkDefault "no";
        AllowHibernation = lib.mkDefault "no";
        AllowHybridSleep = lib.mkDefault "no";
        AllowSuspendThenHibernate = lib.mkDefault "no";
      };
    };
  };
}
