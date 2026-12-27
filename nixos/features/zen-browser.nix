{self, ...}: {
  flake.modules.nixos.zen = import ./_browser.nix {
    inherit self;
    name = "zen";
    package = pkgs: self.packages.${pkgs.stdenv.hostPlatform.system}.zen-browser-plain;
  };
}
