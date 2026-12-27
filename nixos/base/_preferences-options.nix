{lib, ...}: {
  imports = [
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
