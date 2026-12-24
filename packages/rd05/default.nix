{...}: {
  perSystem = {pkgs, ...}: let
    profile = import ./_network.nix;
    overlay = import ./_overlay.nix {inherit pkgs;};
    lab = overlay (profile {});
    source = import ./_source.nix {inherit pkgs;};
  in {
    packages = {
      rd05-lab = lab;
      rd05-source = source;
      rd05-downloads = import ./_downloads.nix {inherit pkgs;};
      rd05-defconfig = import ./_defconfig.nix {inherit pkgs source;};
    };
    checks.rd05-lab = import ./_check.nix {inherit pkgs profile lab;};
  };
}
