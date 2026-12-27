{
  inputs,
  self,
  ...
}: {
  config,
  lib,
  pkgs,
  ...
}: let
  secrets = (import ../_secrets.nix).gru;
  niri = config.desktop.enable && config.programs.niri.enable;
in {
  imports = [
    self.nixosModules.intel
    self.nixosModules.desktop-components
    self.nixosModules.display-mirror
    self.nixosModules.apps
    self.nixosModules.wireguard
    (import ./_bypass.nix {
      inherit self inputs;
      secret = secrets.browsec;
    })
    inputs.sops-nix.nixosModules.default
  ];
  desktop-session.niri.renderDrmDevice = lib.mkIf niri "/dev/dri/by-path/pci-0000:00:02.0-render";
  features.display-mirror.enable = lib.mkDefault niri;
  xdg.portal = {
    enable = true;
    extraPortals = [pkgs.xdg-desktop-portal-gtk];
  };

  # Reaches tai-lung over the tailnet; inbound ports at its ISP are filtered.
  assertions = [
    {
      assertion = !config.services.tailscale.enable || lib.elem config.services.tailscale.useRoutingFeatures ["client" "none"];
      message = "Gru cannot advertise routes over Tailscale.";
    }
  ];
  sops = {
    defaultSopsFile = secrets.file;
    defaultSopsFormat = "yaml";
    age.keyFile = "${config.users.users.${config.preferences.user.name}.home}/.config/sops/age/keys.txt";
  };
}
