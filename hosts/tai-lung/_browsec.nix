{
  config,
  lib,
  ...
}: let
  cfg = config.services.browsec-headless;
  searchers = ["radarr" "sonarr" "lidarr" "prowlarr" "bazarr" "seerr"];
  operators = "browsec-operators";
in {
  users.groups.${operators} = {};
  users.users.${config.preferences.user.name}.extraGroups = [operators];

  services.browsec-headless = {
    enable = true;
    controlGroup = operators;
    country = "best:nl,de";
    tun = {
      enable = true;
      users = searchers;
      mode = "split";
      routing = {
        default = "proxy";
        direct = [
          {
            ipCidr = ["10.0.0.0/8" "172.16.0.0/12" "192.168.0.0/16" "fc00::/7"];
          }
        ];
      };
    };
  };

  systemd.services =
    lib.genAttrs searchers (_: {bindsTo = ["browsec-guard.service"];})
    // {
      browsec-headless.unitConfig.ConditionPathExists = cfg.profile;
      browsec-guard = {
        requiredBy = lib.mkForce [];
        wantedBy = ["sysinit.target"];
        onFailure = lib.mkForce [];
        before = map (name: "${name}.service") searchers;
      };
    };
}
