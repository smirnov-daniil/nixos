{
  config,
  lib,
  ...
}: let
  media = config.sanctum.media;
  cfg = media.bypass;
  link = cfg.provider;
  active = media.enable && link != null;
  layout = import ./_layout.nix {inherit config lib;};
  inherit (lib) types mkOption;
  service = types.strMatching "[a-zA-Z0-9_@.-]+";
  provider = types.submodule {
    options = {
      proxy = mkOption {type = types.nonEmptyStr;};
      probeProxy = mkOption {type = types.nonEmptyStr;};
      guard = mkOption {type = service;};
      tunnel = mkOption {type = service;};
      directNetworks = mkOption {type = types.listOf types.nonEmptyStr;};
      extraServices = mkOption {
        type = types.listOf service;
        default = [];
      };
    };
  };
in {
  options.sanctum.media.bypass = {
    provider = mkOption {
      type = types.nullOr (types.unique {message = "Select only one media routing provider.";} provider);
      default = null;
    };
    noProxy = mkOption {
      type = types.listOf types.nonEmptyStr;
      default = [];
      description = "Additional hosts Jellyfin can reach without the HTTPS proxy.";
    };
  };
  config = lib.mkIf active {
    assertions = [
      {
        assertion = lib.all (name: let
          unit = config.systemd.services.${name} or {};
        in
          (unit.enable or false) && unit.serviceConfig ? ExecStart) [link.guard link.tunnel];
        message = "Media routing requires enabled guard and tunnel services.";
      }
    ];
    systemd.services =
      lib.genAttrs layout.searchers (_: {
        bindsTo = ["${link.guard}.service"];
      })
      // {
        ${
          if active
          then link.guard
          else null
        }.before =
          map (name: "${name}.service") layout.searchers;
        flaresolverr = lib.mkIf config.services.flaresolverr.enable {environment.PROXY_URL = link.proxy;};
        jellyfin.environment = {
          HTTPS_PROXY = link.proxy;
          NO_PROXY = lib.concatStringsSep "," (["localhost" "127.0.0.1" "::1" config.networking.hostName] ++ cfg.noProxy);
        };
      };
  };
}
