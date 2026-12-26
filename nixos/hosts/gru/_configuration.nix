{
  inputs,
  lib,
  self,
}: {host ? import ../../../hosts/gru, ...} @ args: let
  local = host.local or {};
  roles = host.roles or {};
  modules = host.modules or [];
  has = key: builtins.elem key modules;
  secrets = (import ../../../hosts/_secrets.nix).gru;
  solaar =
    if local ? solaar
    then import ./_solaar.nix {inherit lib;} local.solaar
    else null;
  tunnels = local.tunnels or [];
  interfaces = {wg0.envSecret = secrets.wg0;};
  bypass = import ./_bypass.nix {
    inherit self inputs;
    secret = secrets.browsec;
    sourceCountry = local.bypassSource;
  };
  base = import ../_configuration.nix {inherit lib self;} (args
    // {
      directory = ../../../hosts/gru;
      host =
        host
        // {
          local = removeAttrs local ["meshRouting" "bypassSource" "solaar" "tunnels"];
          roles = removeAttrs roles ["bypass" "mesh"];
        };
    });
  wiring = {config, ...}: let
    niri = lib.elem "niri" config.desktop-session.compositors;
  in {
    desktop-session.niri.renderDrmDevice = lib.mkIf niri "/dev/dri/by-path/pci-0000:00:02.0-render";
    features =
      lib.optionalAttrs (has "display-mirror") {
        display-mirror.enable = lib.mkDefault niri;
      }
      // lib.optionalAttrs (solaar != null) {
        solaar.rules = solaar;
      }
      // lib.optionalAttrs (has "wireguard") {
        wireguard.interfaces = lib.getAttrs tunnels interfaces;
      };

    # Reaches tai-lung over the tailnet; inbound ports at its ISP are filtered.
    services.tailscale.useRoutingFeatures = lib.mkIf (roles.mesh == "tailscale") local.meshRouting;
    sops = {
      defaultSopsFile = secrets.file;
      defaultSopsFormat = "yaml";
      age.keyFile = "${config.users.users.${config.preferences.user.name}.home}/.config/sops/age/keys.txt";
    };
  };
in
  assert lib.assertMsg (builtins.isAttrs local && builtins.isAttrs roles && builtins.isList modules) "Invalid Gru local, roles or modules";
  assert lib.assertMsg (has "desktop") "Gru requires desktop";
  assert lib.assertMsg (roles ? mesh && builtins.elem roles.mesh [null "tailscale"]) "Unknown Gru mesh";
  assert lib.assertMsg (
    if local ? meshRouting
    then builtins.elem local.meshRouting ["client" "none"]
    else roles.mesh == null
  ) "Expected client or none routing";
  assert lib.assertMsg (roles ? bypass && builtins.elem roles.bypass [null "browsec-desktop"]) "Unknown Gru bypass";
  assert lib.assertMsg (
    if local ? bypassSource
    then builtins.isString local.bypassSource && builtins.match "[a-z]{2}" local.bypassSource != null
    else roles.bypass == null
  ) "Expected a two-letter bypass source country";
  assert lib.assertMsg (!(local ? solaar) || (has "solaar" && builtins.isString solaar)) "local.solaar requires solaar";
  assert lib.assertMsg (builtins.isList tunnels && lib.allUnique tunnels && lib.all (name: builtins.isString name && interfaces ? ${name}) tunnels) "Unknown or duplicate Gru tunnel";
  assert lib.assertMsg (tunnels == [] || has "wireguard") "Gru tunnels require wireguard";
    base
    // {
      imports =
        base.imports
        ++ bypass roles.bypass
        ++ [
          (
            if roles.mesh == null
            then self.nixosModules.mesh
            else self.nixosModules.mesh-tailscale
          )
          inputs.sops-nix.nixosModules.default
          wiring
        ];
    }
