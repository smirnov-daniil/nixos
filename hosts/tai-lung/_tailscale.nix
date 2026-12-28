{
  config,
  lib,
  ...
}: let
  cfg = config.services.tailscale;
  flags = cfg.extraSetFlags ++ cfg.extraUpFlags;
in {
  assertions = lib.optional cfg.enable {
    assertion = lib.elem "--ssh=false" cfg.extraSetFlags && !lib.any (flag: builtins.match "-{1,2}ssh(=.*)?" flag != null && flag != "--ssh=false") flags;
    message = "Tai Lung requires OpenSSH authentication with Tailscale SSH disabled.";
  };
}
