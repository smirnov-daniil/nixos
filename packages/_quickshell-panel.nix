{
  pkgs,
  shell,
  external ? false,
}: let
  inherit (pkgs) lib;
  package = shell.override {notifications = !external;};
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
