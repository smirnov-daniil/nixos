{self, ...}: let
  inherit (import ../../profiles/appearance.nix) fonts;
in {
  flake.nixosModules.desktop-components = {pkgs, ...}: {
    imports = [
      self.modules.nixos.desktop-session
      self.nixosModules.gtk
      self.nixosModules.pipewire
    ];

    fonts.packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      ubuntu-sans
      cm_unicode
      corefonts
      unifont
    ];

    fonts.fontconfig.defaultFonts = {
      serif = [fonts.sans];
      sansSerif = [fonts.sans];
      monospace = [fonts.mono];
    };

    hardware = {
      bluetooth.enable = true;
      bluetooth.powerOnBoot = true;
    };
  };
}
