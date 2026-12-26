{
  pkgs,
  shell,
}: let
  qs = pkgs.lib.getExe shell;
in
  pkgs.writeShellApplication {
    name = "desktop-lock";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      timeout 4 ${qs} ipc call lock lock
      until [[ $(timeout 1 ${qs} ipc call lock secure) == true ]]; do
        if ((SECONDS >= 4)); then
          echo 'No confirmation of session lock' >&2
          exit 1
        fi
        sleep 0.05
      done
    '';
  }
