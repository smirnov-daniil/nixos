{
  lib,
  pkgs,
}: let
  noHistory = pkgs.applyPatches {
    name = "quickshell-external-notifications";
    src = ./quickshell;
    patches = [./external-notifications.patch];
    patchFlags = ["-p1" "--fuzz=0"];
    postPatch = ''
      rm Services/Notifs.qml Modules/Notifications/{History,Popups}.qml
    '';
  };
  mako = pkgs.writeShellApplication {
    name = "session-notifications";
    text = ''
      exec ${lib.getExe pkgs.mako} -c ${pkgs.writeText "mako.conf" "max-history=0\n"}
    '';
  };
in {
  quickshell = shell: shell;
  mako = shell:
    shell.overrideAttrs (previous: {
      buildCommand =
        previous.buildCommand
        + ''
          launcher=$(readlink -f "$out/bin/quickshell")
          unlink "$out/bin/quickshell"
          substitute "$launcher" "$out/bin/quickshell" --replace-fail "${./quickshell}" "${noHistory}"
          chmod +x "$out/bin/quickshell"
        '';
      passthru =
        previous.passthru
        // {
          notificationDaemon = mako;
          configDir = noHistory;
        };
    });
}
