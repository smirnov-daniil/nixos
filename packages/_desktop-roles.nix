{lib}: let
  terminalExecArgs = ["-e"];
in {
  inherit terminalExecArgs;
  defaultTerminal = packages: lib.getExe packages.ghostty;
  terminal = exe: execArgs: {
    inherit exe;
    command = [exe] ++ execArgs;
  };
  browser = package:
    if package == null
    then null
    else let
      exe = lib.getExe package;
      name = lib.getName package;
    in {
      inherit exe;
      label = lib.toUpper (lib.substring 0 1 name) + lib.substring 1 (-1) name;
      open = url: [exe url];
    };
}
