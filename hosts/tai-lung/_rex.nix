{
  rex,
  user,
}: {
  environment.systemPackages = [rex];
  users.users.${user}.linger = true;
  systemd.user.services.rex = {
    description = "Personal Rex server";
    wantedBy = ["default.target"];
    unitConfig.ConditionUser = user;
    restartIfChanged = false;
    environment = {
      TERMINFO_DIRS = "${rex}/share/terminfo:";
      REX_CGROUP_DELEGATED = "1";
    };
    serviceConfig = {
      Type = "notify";
      ExecStart = "${rex}/bin/rex server run";
      Restart = "always";
      RestartSec = "5s";
      KillMode = "mixed";
      OOMPolicy = "continue";
      Delegate = true;
      DelegateSubgroup = "server";
    };
  };
}
