{
  self,
  lib,
  ...
}: {
  flake.modules.nixos.ghostty = import ./_terminal.nix {
    inherit self;
    name = "ghostty";
    package = pkgs: self.packages.${pkgs.stdenv.hostPlatform.system}.ghostty;
    execArgs = (import ../../packages/_desktop-roles.nix {inherit lib;}).terminalExecArgs;
  };
}
