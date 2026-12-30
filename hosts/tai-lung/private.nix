{
  config,
  lib,
  ...
}: let
  inherit (config.features.mesh) link;
  networks = config.features.deploy-rs.server.lanNetworks ++ lib.optionals (link != null) link.prefixes;
  private = ["ttyd" "homepage" "updaterr"];
in {
  sanctum = lib.genAttrs private (_: {
    allowedNetworks =
      if networks == []
      then ["127.0.0.1/32" "::1/128"]
      else networks;
  });
  assertions =
    map (name: {
      assertion =
        !(config.sanctum.services.${name}.enable or false)
        || (networks != [] && config.sanctum.services.${name}.allowedNetworks == networks);
      message = "Tai Lung private network policy mismatch for ${name}.";
    })
    private;
}
