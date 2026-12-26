{
  pkgs,
  host,
  downloads ? import ../_downloads.nix {inherit pkgs;},
  env ? import ../_build-env.nix {inherit pkgs;},
}: let
  inherit (host.config) firmware;
  source = import ../_source.nix {
    inherit pkgs;
    inherit (firmware) extraPackages;
    firmwarePublicKey = pkgs.lib.removeSuffix "\n" (builtins.readFile firmware.publicKey);
    chpasswd = true;
    ed25519 = true;
  };
  config = import ../_defconfig.nix {
    inherit pkgs source;
    inherit (firmware) configHash extraPackages;
  };
  lab = import ../../../hosts/slade/_profile.nix {inherit pkgs host;};
  build = mode: import ../_firmware.nix {inherit pkgs downloads env source config lab mode;};
in {
  inherit source config lab;
  prepare = build "prepare";
  world = build "world";
}
