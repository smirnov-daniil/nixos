{
  platform = "nixos";
  profiles = ["system" "personal"];
  modules = [
    "intel"
    "desktop"
    "display-mirror"
    "apps"
    "solaar"
    "wireguard"
    "deploy-rs-initiator"
  ];
  sessions = ["niri"];
  roles = {
    terminal = "ghostty";
    browser = "zen";
    notifications = "quickshell";
    bypass = "browsec-desktop";
    mesh = "tailscale";
  };
  settings = {
    time.timeZone = "Europe/Moscow";
    desktop-session.loginManager = "greetd";
    features.apps.enable = true;
    features.solaar.enable = true;
    features.deploy-rs.initiator.enable = true;
    services.fstrim.enable = true;
    services.fwupd.enable = true;
    services.thermald.enable = true;
    zramSwap.enable = true;
  };
  local = {
    wheel = true;
    polkitExec = true;
    meshRouting = "client";
    bypassSource = "ru";
    tunnels = ["wg0"];
    solaar = {
      keyboard = "C2A1F3DE";
      mouse = "64E42C7A";
      from = 1;
      to = 0;
    };
  };
}
