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
    };
    config = lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = media.enable;
          message = "sanctum.media.browsec requires sanctum.media.enable.";
        }
      ];
      sanctum.media.bypass.provider = {
        inherit proxy;
        probeProxy = "socks5h://${socks.address}:${toString socks.port}";
        guard = "browsec-guard";
        tunnel = "browsec-tun";
        directNetworks = lib.concatMap (rule: rule.ipCidr or []) config.services.browsec-headless.tun.routing.direct;
        extraServices = ["browsec-headless"];
      };
      sanctum.tcpPorts.browsec = [socks.port];
      users.groups.${operators} = {};
      users.users = lib.genAttrs cfg.operators (_: {extraGroups = lib.mkAfter [operators];});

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
          users = searchers ++ layout.downloaders;
          mode = "split";
          routing = {
            default = "proxy";
            direct = [
              {
                ipCidr = layout.privateNetworks;
              }
            ];
          };
        };
      };

      systemd.services.browsec-guard = {
        requiredBy = lib.mkForce [];
        wantedBy = ["sysinit.target"];
        onFailure = lib.mkForce [];
      };
    };
  };
}
