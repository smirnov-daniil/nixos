{...}: let
  inherit (import ../../profiles/appearance.nix) fonts;
in {
  flake.modules.nixos.desktop-components = {
    pkgs,
    config,
    lib,
    ...
  }: {
    imports = [./_desktop.nix];
    config = lib.mkIf config.desktop.enable {
      fonts.packages = with pkgs; [
        nerd-fonts.jetbrains-mono
        ubuntu-sans
        cm_unicode
        corefonts
        unifont
      ];

      fonts.fontconfig.defaultFonts = lib.mapAttrs (_: lib.mkDefault) {
        serif = [fonts.sans];
        sansSerif = [fonts.sans];
        monospace = [fonts.mono];
      };

      hardware.bluetooth.enable = lib.mkDefault true;
    };
  };
}
