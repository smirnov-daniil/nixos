{self, ...}: {
  flake.modules.nixos.foot = import ./_terminal.nix {
    inherit self;
    name = "foot";
    package = pkgs: pkgs.foot;
    execArgs = ["-e"];
  };
}
