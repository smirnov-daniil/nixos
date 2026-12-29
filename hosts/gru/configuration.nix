{
  inputs,
  self,
  ...
}: {
  config,
  lib,
  ...
}: let
  secrets = (import ../_secrets.nix).gru;
  niri = config.desktop.enable && config.programs.niri.enable;
in {
  imports = [
    (import ./_bypass.nix {
      inherit self inputs;
      secret = secrets.browsec;
    })
    inputs.sops-nix.nixosModules.default
  ];
  desktop-session.niri.renderDrmDevice = lib.mkIf niri (lib.mkDefault (import ./_intel.nix lib).render);
  features.display-mirror.enable = lib.mkDefault niri;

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
    age.keyFile = "${config.users.users.${config.features.user-account.name}.home}/.config/sops/age/keys.txt";
  };
}
