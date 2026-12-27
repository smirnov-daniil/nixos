{
  meshOpenFirewall,
  meshRouting,
  meshSsh,
  acceptMeshDns,
}: {
  config,
  lib,
  ...
}: let
  cfg = config.services.tailscale;
  flags = cfg.extraSetFlags ++ cfg.extraUpFlags;
in {
  config = lib.mkIf cfg.enable {
    services.tailscale = {
      openFirewall = meshOpenFirewall;
      useRoutingFeatures = meshRouting;
      # Tailscale SSH intercepts port 22 before OpenSSH can enforce the deploy key and source limits.
      extraSetFlags = ["--ssh=${lib.boolToString meshSsh}" "--accept-dns=${lib.boolToString acceptMeshDns}"];
    };
    assertions = [
      {
        assertion = !meshSsh && lib.elem "--ssh=false" cfg.extraSetFlags && !lib.any (flag: builtins.match "-{1,2}ssh(=.*)?" flag != null && flag != "--ssh=false") flags;
        message = "Tai Lung requires meshSsh = false and OpenSSH authentication.";
      }
    ];
  };
}
