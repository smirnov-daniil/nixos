{lib}: let
  terminalExecArgs = ["-e"];
in {
  inherit terminalExecArgs;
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

  select = {
    packages,
    pkgs,
  }: {
    terminal ? "ghostty",
    browser ? "zen",
  }: let
    terminals = {
      inherit (packages) ghostty;
      inherit (pkgs) foot;
    };
    browsers = {
      zen = packages.zen-browser-plain;
      inherit (pkgs) chromium;
    };
  in
    assert lib.assertMsg (builtins.isString terminal && terminals ? ${terminal}) "unknown roles.terminal";
    assert lib.assertMsg (browser == null || (builtins.isString browser && browsers ? ${browser})) "unknown roles.browser"; {
      terminalPackage = terminals.${terminal};
      browserPackage =
        if browser == null
        then null
        else browsers.${browser};
    };
}
