{self, ...}: let
  inherit (import ../../profiles/appearance.nix) fonts;
in {
  flake.nixosModules.desktop = {pkgs, ...}: {
    imports = [
      self.nixosModules.desktop-session
      self.nixosModules.gtk
      self.nixosModules.pipewire
    ];

    networking.networkmanager.enable = true;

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

    time.timeZone = "Europe/Moscow";

    hardware = {
      bluetooth.enable = true;
      bluetooth.powerOnBoot = true;
    };
  };
}
