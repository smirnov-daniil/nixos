{
  pkgs,
  lock,
  settings,
}: let
  inherit (pkgs) lib;
  blank = toString settings.blankAfter;
in
  blankCommand:
    pkgs.writeShellApplication {
      name = "idle";
      runtimeInputs = [pkgs.swayidle];
      text = ''
        exec swayidle -w \
          timeout ${toString settings.lockAfter} '${lib.getExe lock}' \
          timeout ${blank} ${blankCommand} \
          lock '${lib.getExe lock}' \
          before-sleep '${lib.getExe lock}'
      '';
    }
