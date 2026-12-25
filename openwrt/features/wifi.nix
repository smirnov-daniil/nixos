{lib, ...}: let
  inherit (lib) mkOption types;
in {
  options.features.wifi = {
    ssid = mkOption {type = types.strMatching "[A-Za-z0-9._ -]{1,32}";};
    country = mkOption {type = types.strMatching "[A-Z]{2}";};
    channel2g = mkOption {type = types.enum [1 6 11];};
    channel5g = mkOption {type = types.enum [36 40 44 48];};
    passwordSecret = mkOption {type = types.enum ["wifi_psk"];};
  };
}
