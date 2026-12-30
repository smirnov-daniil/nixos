{
  pkgs,
  host,
  downloads ? import ../downloads.nix {inherit pkgs;},
  env ? import ../build-env.nix {inherit pkgs;},
}: let
  inherit (host.config) firmware;
  source = import ../source.nix {
    inherit pkgs;
    inherit (firmware) extraPackages;
    firmwarePublicKey = pkgs.lib.removeSuffix "\n" (builtins.readFile firmware.publicKey);
    chpasswd = true;
    ed25519 = true;
  };
  config = import ../defconfig.nix {
    inherit pkgs source;
    inherit (firmware) configHash extraPackages;
  };
  lab = import ./profile.nix {inherit pkgs host;};
  build = mode: import ../firmware.nix {inherit pkgs downloads env source config lab mode;};
in {
  inherit source config lab;
  prepare = build "prepare";
  world = build "world";
}
