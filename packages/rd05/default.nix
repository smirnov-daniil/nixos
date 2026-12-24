{...}: {
  perSystem = {pkgs, ...}: let
    profile = import ./_network.nix;
    overlay = import ./_overlay.nix {inherit pkgs;};
    lab = overlay (profile {});
    source = import ./_source.nix {inherit pkgs;};
  in {
    packages =
      {
        rd05-lab = lab;
        rd05-source = source;
        rd05-downloads = import ./_downloads.nix {inherit pkgs;};
        rd05-defconfig = import ./_defconfig.nix {inherit pkgs source;};
      }
      // pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        rd05-build-env = import ./_build-env.nix {inherit pkgs;};
      };
    checks.rd05-lab = import ./_check.nix {inherit pkgs profile lab;};
  };
}
