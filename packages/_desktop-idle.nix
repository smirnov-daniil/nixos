{
  pkgs,
  lock,
  umbriel,
  settings,
}: let
  inherit (pkgs) lib;
  blank = toString settings.blankAfter;
in
  compositor:
    pkgs.writeShellApplication {
      name = "idle";
      runtimeInputs = [pkgs.swayidle];
      text = ''
        exec swayidle -w \
          timeout ${toString settings.lockAfter} '${lib.getExe lock}' \
          ${
          if compositor == "niri"
          then "timeout ${blank} '${lib.getExe pkgs.niri} msg action power-off-monitors'"
          else "timeout ${blank} '${umbriel}/bin/umbriel msg dpms-off' resume '${umbriel}/bin/umbriel msg dpms-on'"
        } \
          lock '${lib.getExe lock}' \
          before-sleep '${lib.getExe lock}'
      '';
    }
