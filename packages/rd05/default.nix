{self, ...}: {
  perSystem = {pkgs, ...}: let
    profile = import ./network.nix;
    overlay = import ./overlay.nix {inherit pkgs;};
    lab = overlay (profile {});
    host = self.openwrtConfigurations.slade;
    homeLan = import ./home-lan.nix {inherit pkgs host;};
    homeExample = import ./home-example.nix {inherit pkgs;};
    source = import ./source.nix {inherit pkgs;};
    downloads = import ./downloads.nix {inherit pkgs;};
    release = import ./release.nix {inherit pkgs downloads;};
    config = import ./defconfig.nix {inherit pkgs source;};
    env = import ./build-env.nix {inherit pkgs;};
    slade = import ./slade/build.nix {inherit pkgs downloads env host;};
    firmware = mode: import ./firmware.nix {inherit pkgs env source downloads config lab mode;};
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
        rd05-net-test = import ./net-test.nix {inherit pkgs downloads lab homeExample homeLan;};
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
      {rd05-lab = import ./check.nix {inherit pkgs profile lab;};}
      // pkgs.lib.optionalAttrs (pkgs.stdenv.hostPlatform.system == "x86_64-linux") {
        rd05-release = release.check;
      };
  };
}
