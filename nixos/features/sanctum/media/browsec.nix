{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.sanctum-media-browsec = {
    config,
    lib,
    ...
  }: let
    media = config.sanctum.media;
    cfg = media.browsec;
    layout = import ./_layout.nix {inherit config lib;};
    inherit (layout) searchers;
    operators = "browsec-operators";
    socks = config.services.browsec-headless.socks;
    proxy = "socks5://${socks.address}:${toString socks.port}";
  in {
    imports = [self.nixosModules.sanctum-media inputs.browsec-headless.nixosModules.tun];
    options.sanctum.media.browsec = {
      enable = lib.mkEnableOption "Browsec split routing for media services";
      operators = lib.mkOption {
        type = lib.types.listOf lib.types.nonEmptyStr;
        default = [];
      };
      noProxy = lib.mkOption {
        type = lib.types.listOf lib.types.nonEmptyStr;
        default = [];
        description = "Additional hosts Jellyfin can reach without the HTTPS proxy.";
      };
    };
    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = media.enable;
          message = "sanctum.media.browsec requires sanctum.media.enable.";
        }
      ];
      sanctum.tcpPorts.browsec = [socks.port];
      users.groups.${operators} = {};
      users.users = lib.genAttrs cfg.operators (_: {extraGroups = [operators];});

      sops.secrets."browsec/credentials" = {
        owner = "root";
        restartUnits = ["browsec-headless.service"];
      };

      services.browsec-headless = {
        enable = true;
        controlGroup = operators;
        auth = {
          credentialsFile = config.sops.secrets."browsec/credentials".path;
          autoLogin = true;
          autoRelogin = true;
        };
        tun = {
          enable = true;
          users = searchers ++ lib.optionals media.musicFetch.enable layout.downloaders;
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
          flaresolverr = lib.mkIf config.services.flaresolverr.enable {environment.PROXY_URL = proxy;};
          jellyfin.environment = {
            HTTPS_PROXY = proxy;
            NO_PROXY = lib.concatStringsSep "," (["localhost" "127.0.0.1" "::1" config.networking.hostName] ++ cfg.noProxy);
          };
          browsec-guard = {
            requiredBy = lib.mkForce [];
            wantedBy = ["sysinit.target"];
            onFailure = lib.mkForce [];
            before = map (name: "${name}.service") searchers;
          };
        };
    };
  };
}
