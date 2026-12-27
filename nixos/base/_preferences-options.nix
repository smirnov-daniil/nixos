{lib, ...}: {
  imports = [
    ../features/_session-startup.nix
    (lib.mkAliasOptionModule ["preferences" "autostart"] ["desktop-session" "autostart"])
    (lib.mkAliasOptionModule ["preferences" "niri" "autostart"] ["desktop-session" "niri" "autostart"])
    (lib.mkAliasOptionModule ["preferences" "niri" "binds"] ["desktop-session" "niri" "binds"])
    (lib.mkAliasOptionModule ["preferences" "niri" "renderDrmDevice"] ["desktop-session" "niri" "renderDrmDevice"])
    (lib.mkAliasOptionModule ["preferences" "hostname"] ["networking" "hostName"])
  ];
  options.preferences = {
    user = {
      name = lib.mkOption {
        type = lib.types.str;
        default = "ds2";
      };
      fullname = lib.mkOption {
        type = lib.types.str;
        default = (import ../../profiles/author.nix).fullname;
      };
    };
  };
}
