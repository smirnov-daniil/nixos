{
  pkgs,
  downloads ? import ../_downloads.nix {inherit pkgs;},
  env ? import ../_build-env.nix {inherit pkgs;},
}: let
  source = import ../_source.nix {
    inherit pkgs;
    firmwarePublicKey = pkgs.lib.removeSuffix "\n" (builtins.readFile ./firmware.pub);
    chpasswd = true;
  };
  config = import ../_defconfig.nix {
    inherit pkgs source;
    chpasswd = true;
  };
  lab = import ../../../hosts/slade/_profile.nix {inherit pkgs;};
  build = mode: import ../_firmware.nix {inherit pkgs downloads env source config lab mode;};
in {
  inherit source config lab;
  prepare = build "prepare";
  world = build "world";
}
