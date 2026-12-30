{
  lib,
  settings,
}: let
  inherit (settings) keys nix;
  open =
    if keys.open == "space"
    then "<space>"
    else keys.open;
  formatter = lib.concatMapStringsSep ", " builtins.toJSON ([nix.formatter] ++ nix.formatterArgs);
in
  builtins.replaceStrings
  ["@open@" "@save@" "@quit@" "@server@" "@formatter@"]
  [open keys.save keys.quit nix.server formatter]
  (builtins.readFile ./kakrc.in)
