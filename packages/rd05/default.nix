{self, ...}: {
  perSystem = {pkgs, ...}: let
    profile = import ./_network.nix;
    overlay = import ./_overlay.nix {inherit pkgs;};
    lab = overlay (profile {});
    host = self.openwrtConfigurations.slade;
    homeLan = import ./_home-lan.nix {inherit pkgs host;};
    homeExample = import ./_home-example.nix {inherit pkgs;};
    source = import ./_source.nix {inherit pkgs;};
    downloads = import ./_downloads.nix {inherit pkgs;};
    release = import ./_release.nix {inherit pkgs downloads;};
    config = import ./_defconfig.nix {inherit pkgs source;};
    env = import ./_build-env.nix {inherit pkgs;};
    slade = import ./slade/_build.nix {inherit pkgs downloads env host;};
    firmware = mode: import ./_firmware.nix {inherit pkgs env source downloads config lab mode;};
  in {
    packages =
      {
        rd05-lab = lab;
        rd05-home-example = homeExample;
        rd05-home-lan = homeLan;
        rd05-slade = slade.lab;
        rd05-deploy-preview = pkgs.runCommand "rd05-deploy-preview.json" {nativeBuildInputs = [pkgs.uci pkgs.python3];} ''
          python3 -I ${./deploy-preview.py} ${lab} ${homeExample} > "$out"
        '';
        rd05-source = source;
        rd05-downloads = downloads;
        rd05-defconfig = config;
      }
      // pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        rd05-build-env = env;
        rd05-release = release.package;
        rd05-net-test = import ./_net-test.nix {inherit pkgs downloads lab homeExample homeLan;};
        slade-deploy-test = import ../../tests/rd05/_slade.nix {
          inherit pkgs;
          profile = slade.lab;
          lan = homeLan;
        };
        slade-firmware = slade.world;
        slade-prepare = slade.prepare;
        rd05-prepare = firmware "prepare";
        rd05-firmware = firmware "world";
      };
    checks =
      {rd05-lab = import ./_check.nix {inherit pkgs profile lab;};}
      // pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        rd05-release = release.check;
      };
  };
}
