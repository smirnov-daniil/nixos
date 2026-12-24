{...}: {
  perSystem = {pkgs, ...}: let
    profile = import ./_network.nix;
    overlay = import ./_overlay.nix {inherit pkgs;};
    lab = overlay (profile {});
  in {
    packages.rd05-lab = lab;
    checks.rd05-lab = import ./_check.nix {inherit pkgs profile lab;};
  };
}
