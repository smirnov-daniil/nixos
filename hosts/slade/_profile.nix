{pkgs}: let
  inherit (pkgs) lib;
  plan = import ../_home-lan.nix {inherit lib;};
  profile = import ../../packages/rd05/_home-profile.nix {inherit lib plan;};
  admin = lib.removeSuffix "\n" (builtins.readFile ../../packages/rd05/slade/admin.pub);
in
  assert builtins.match "ssh-ed25519 [A-Za-z0-9+/]{68} [A-Za-z0-9_-]+" admin != null;
    import ../../packages/rd05/_overlay.nix {
      inherit pkgs;
      inherit (plan) hostname;
      authorizedKey = admin;
    }
    profile
