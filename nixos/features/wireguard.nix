{inputs, ...}: {
  flake.modules.nixos.wireguard = {
    config,
    lib,
    ...
  }: let
    cfg = config.features.wireguard;
    names = builtins.attrNames cfg.interfaces;
    secrets = lib.unique (lib.mapAttrsToList (_: iface: iface.envSecret) cfg.interfaces);
    manager = config.networking.networkmanager;

    # envsubst fills every profile from one EnvironmentFile shared by the whole
    # ensure-profiles service, so each interface gets its own variable prefix.
    prefixOf = name: lib.toUpper (builtins.replaceStrings ["-" "."] ["_" "_"] name);

    fields = ["PRIVATE_KEY" "MTU" "ADDRESS" "DNS" "PEER_PUBLIC_KEY" "PEER_ENDPOINT" "PEER_ALLOWED_IPS" "PEER_KEEPALIVE"];
    variables = name: lib.genAttrs fields (suffix: "${prefixOf name}_${suffix}");
    mkProfile = name: iface: let
      var = lib.mapAttrs (_: key: "$" + key) (variables name);
    in {
      connection = {
        inherit (iface) id autoconnect;
        type = "wireguard";
        interface-name = name;
      };
      wireguard = {
        private-key = var.PRIVATE_KEY;
        mtu = var.MTU;
      };
      "wireguard-peer.${var.PEER_PUBLIC_KEY}" = {
        endpoint = var.PEER_ENDPOINT;
        allowed-ips = var.PEER_ALLOWED_IPS;
        persistent-keepalive = var.PEER_KEEPALIVE;
      };
      ipv4 = {
        address1 = var.ADDRESS;
        dns = var.DNS;
        method = "manual";
      };
    };
  in {
    imports = [inputs.sops-nix.nixosModules.default];

    options.features.wireguard.interfaces = lib.mkOption {
      default = {};
      example = lib.literalExpression ''{wg0.envSecret = "wireguard/wg0-env";}'';
      description = ''
        WireGuard NetworkManager profiles whose values all come from sops.

        Nothing about the tunnel reaches the Nix store: the generated profile is
        a skeleton of envsubst placeholders that NetworkManager-ensure-profiles
        substitutes from the named secret at runtime.
      '';
      type = lib.types.attrsOf (lib.types.submodule ({name, ...}: {
        options = {
          envSecret = lib.mkOption {
            type = lib.types.nonEmptyStr;
            description = ''
              Name of the sops secret holding this interface's EnvironmentFile.
              Define ${lib.concatStringsSep ", " (builtins.attrValues (variables name))}.
              The service checks that the names are defined before replacing
              profiles. Dots and dashes map to underscores in the prefix.
            '';
          };
          id = lib.mkOption {
            type = lib.types.addCheck lib.types.nonEmptyStr (id: !lib.any (s: lib.hasInfix s id) ["$" "\n" "\r"]);
            default = name;
            description = "Connection name NetworkManager shows for the profile.";
          };
          autoconnect = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Bring the tunnel up automatically instead of on demand.";
          };
        };
      }));
    };

    config = lib.mkIf (cfg.interfaces != {}) {
      assertions = [
        {
          assertion = manager.enable;
          message = "features.wireguard.interfaces requires networking.networkmanager.enable.";
        }
        {
          assertion = lib.all (name: builtins.match "[A-Za-z_][A-Za-z0-9_.-]{0,14}" name != null) names;
          message = "WireGuard interface names must start with a letter or underscore and use at most 15 letters, digits, dots, dashes or underscores.";
        }
        {
          assertion = lib.allUnique (map prefixOf names);
          message = "WireGuard interfaces need distinct environment prefixes after uppercasing and replacing dots and dashes with underscores.";
        }
        {
          assertion = lib.allUnique (lib.mapAttrsToList (_: iface: iface.id) cfg.interfaces);
          message = "WireGuard connection names must be distinct.";
        }
      ];

      networking.networkmanager.enable = lib.mkDefault true;
      # /run/secrets.d rotates on activation, and ensure-profiles only reads its
      # EnvironmentFile at start, so it has to be restarted with the secret.
      sops.secrets = lib.genAttrs secrets (_: {
        restartUnits = ["NetworkManager-ensure-profiles.service"];
      });

      systemd.services.NetworkManager-ensure-profiles.preStart = lib.mkIf manager.enable (
        lib.concatMapStrings (name:
          lib.concatMapStrings (key: ''
            if [[ ! -v ${key} ]]; then
              echo "Missing WireGuard variable ${key} for ${name}" >&2
              exit 1
            fi
          '') (builtins.attrValues (variables name)))
        names
      );

      networking.networkmanager.ensureProfiles = {
        environmentFiles = map (name: config.sops.secrets.${name}.path) secrets;
        profiles = lib.mapAttrs mkProfile cfg.interfaces;
      };
    };
  };
}
