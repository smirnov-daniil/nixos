{self, ...}: {
  flake.modules.nixos.chromium = import ./_browser.nix {
    inherit self;
    name = "chromium";
    package = pkgs: pkgs.chromium;
  };
}
