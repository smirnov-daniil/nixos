{
  flake.nixosModules.mesh = {
    config,
    lib,
    ...
  }: let
    inherit (lib) types mkOption;
    inherit (config.features.mesh) link trustInterface;
    validAddresses = import ./_mesh-addresses.nix {inherit lib;};
    connection = types.submodule {
      options = {
        interface = mkOption {
          type = types.addCheck (types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_.-]{0,14}") (name: name != "lo");
        };
        endpoint = mkOption {type = types.str;};
        prefixes = mkOption {type = types.listOf types.str;};
        privateHttps = mkOption {
          type = types.nullOr (types.functionTo (types.attrsOf types.raw));
          default = null;
          description = "Build a private HTTPS systemd service for a name, port, loopback URL and backend unit.";
        };
        directIPv4Probe = mkOption {
          type = types.nullOr (types.enum ["tailscale-ping"]);
          default = null;
          description = "Method for discovering a direct IPv4 endpoint, before checking its LAN route.";
        };
      };
    };
  in {
    options.features.mesh = {
      link = mkOption {
        type = types.nullOr (types.uniq connection);
        default = null;
        apply = value:
          assert lib.assertMsg (value == null || validAddresses value.endpoint value.prefixes) "Mesh requires a node name or in-range IPv4 address and private IPv4 and IPv6 prefixes.";
            builtins.deepSeq value value;
        description = "Active mesh adapter: tunnel interface, node address and private IPv4 and IPv6 prefixes, in that order.";
      };
      trustInterface = lib.mkEnableOption "firewall trust for the active mesh interface";
    };

    config.networking.firewall.trustedInterfaces = lib.mkIf (link != null && trustInterface) [link.interface];
  };
}
