{
  pkgs,
  host,
}: let
  inherit (pkgs) lib;
  inherit (host) plan profile;
  admin = lib.removeSuffix "\n" (builtins.readFile host.config.features.ssh.authorizedKey);
in
  assert builtins.match "ssh-ed25519 [A-Za-z0-9+/]{68} [A-Za-z0-9_-]+" admin != null;
    import ../../packages/rd05/_overlay.nix {
      inherit pkgs;
      inherit (plan) hostname;
      authorizedKey = admin;
    }
    profile
