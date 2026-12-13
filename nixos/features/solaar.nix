_: {
  flake.nixosModules.solaar = {
    config,
    lib,
    pkgs,
    ...
  }: let
    cfg = config.features.solaar;
    rulesFile = pkgs.writeText "solaar-rules.yaml" cfg.rules;
  in {
    options.features.solaar = {
      enable =
        lib.mkEnableOption "Solaar and udev access to Logitech Unifying/Bolt receivers";

      rules = lib.mkOption {
        type = lib.types.nullOr lib.types.lines;
        default = null;
        description = ''
          Contents of ~/.config/solaar/rules.yaml for every user. When set, the
          file is a read-only symlink into the store, so the rule editor in the
          Solaar GUI cannot save changes.
        '';
      };
    };

    # Solaar from systemPackages alone cannot open the receiver's root-only
    # /dev/hidraw* nodes; programs.solaar also enables
    # hardware.logitech.wireless, which installs the uaccess udev rules.
    config = lib.mkIf cfg.enable {
      programs.solaar = {
        enable = true;
        # Rules only run while Solaar is running: start it with the session.
        userService.enable = true;
      };

      systemd.user.tmpfiles.rules = lib.mkIf (cfg.rules != null) [
        "d %h/.config/solaar 0755 - - -"
        "L+ %h/.config/solaar/rules.yaml - - - - ${rulesFile}"
      ];
    };
  };
}
