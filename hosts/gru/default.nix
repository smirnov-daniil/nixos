{
  custom-hardware.intelgpu.enable = true;
  profiles.system.enable = true;
  profiles.personal.enable = true;
  access.wheel = true;
  security.polkit.enablePkexecWrapper = true;
  time.timeZone = "Europe/Moscow";

  desktop.ghostty.primary = true;
  desktop.zen.primary = true;
  desktop.enable = true;
  desktop.panel.quickshell.enable = true;
  programs.niri.enable = true;
  desktop-session.loginManager = "greetd";
  programs.solaar.enable = true;
  features.solaar.switch = {
    keyboard = "C2A1F3DE";
    mouse = "64E42C7A";
    from = 1;
    to = 0;
  };
  features.apps.enable = true;
  features.deploy-rs.initiator.enable = true;
  features.wireguard.interfaces.wg0.envSecret = "wireguard/wg0-env";

  services = {
    tailscale = {
      enable = true;
      useRoutingFeatures = "client";
    };
    browsec-headless = {
      desktop.enable = true;
      auth.sourceCountry = "ru";
    };
    fstrim.enable = true;
    fwupd.enable = true;
    thermald.enable = true;
  };
  zramSwap.enable = true;
}
