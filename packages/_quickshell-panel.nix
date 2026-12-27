{
  pkgs,
  shell,
  external ? false,
}: let
  inherit (pkgs) lib;
  noHistory = pkgs.applyPatches {
    name = "quickshell-external-notifications";
    src = ./quickshell;
    patches = [./external-notifications.patch];
    patchFlags = ["-p1" "--fuzz=0"];
    postPatch = ''
      rm Services/Notifs.qml Modules/Notifications/{History,Popups}.qml
    '';
  };
  package =
    if !external
    then shell
    else
      shell.overrideAttrs (previous: {
        buildCommand =
          previous.buildCommand
          + ''
            launcher=$(readlink -f "$out/bin/quickshell")
            unlink "$out/bin/quickshell"
            substitute "$launcher" "$out/bin/quickshell" --replace-fail "${./quickshell}" "${noHistory}"
            chmod +x "$out/bin/quickshell"
          '';
        passthru = previous.passthru // {configDir = noHistory;};
      });
  qs = lib.getExe package;
  toggle = target: [qs "ipc" "call" target "toggle"];
in {
  inherit package;
  lock = import ./_quickshell-lock.nix {
    inherit pkgs;
    shell = package;
  };
  notifications = !external;
  menu = toggle "shortcuts";
  commands =
    {
      launcher = toggle "launcher";
      clipboard = toggle "clipboard";
      windows = toggle "windows";
      session = toggle "session";
      control = toggle "controlcenter";
    }
    // lib.optionalAttrs (!external) {history = toggle "history";};
}
