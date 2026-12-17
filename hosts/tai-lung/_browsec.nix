{
  config,
  lib,
  ...
}: let
  searchers = ["radarr" "sonarr" "lidarr" "prowlarr" "bazarr" "seerr"];
  operators = "browsec-operators";
  socks = config.services.browsec-headless.socks;
in {
  users.groups.${operators} = {};
  users.users.${config.preferences.user.name}.extraGroups = [operators];

  sops.secrets."browsec/credentials" = {
    owner = "root";
    restartUnits = ["browsec-headless.service"];
  };

  services.browsec-headless = {
    enable = true;
    controlGroup = operators;
    country = "best:nl,de";
    auth = {
      credentialsFile = config.sops.secrets."browsec/credentials".path;
      sourceCountry = "ru";
      autoLogin = true;
      autoRelogin = true;
    };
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
      flaresolverr.environment.PROXY_URL = "socks5://${socks.address}:${toString socks.port}";
      browsec-guard = {
        requiredBy = lib.mkForce [];
        wantedBy = ["sysinit.target"];
        onFailure = lib.mkForce [];
        before = map (name: "${name}.service") searchers;
      };
    };
}
