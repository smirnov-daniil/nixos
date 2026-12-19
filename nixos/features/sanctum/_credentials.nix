{
  config,
  lib,
  pkgs,
  ...
}: let
  requests = config.sanctum.generatedCredentials;
  keys = "/var/lib/tai-media-keys";
  generator = "tai-media-keys.service";
  consumers = name: units:
    lib.genAttrs units (_: {
      requires = [generator];
      after = [generator];
      serviceConfig.LoadCredentialEncrypted = ["${name}:${keys}/${name}"];
    });
in {
  options.sanctum.generatedCredentials = lib.mkOption {
    internal = true;
    type = lib.types.attrsOf (lib.types.listOf lib.types.nonEmptyStr);
    default = {};
  };

  config.systemd.services = lib.mkIf (requests != {}) (lib.mkMerge (
    lib.mapAttrsToList consumers requests
    ++ [
      {
        tai-media-keys = {
          unitConfig.ConditionPathExists = config.sanctum.media.requiredPaths or [];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            StateDirectory = "tai-media-keys";
            StateDirectoryMode = "0700";
            UMask = "0077";
          };
          script = ''
            set -euo pipefail
            for name in ${lib.escapeShellArgs (builtins.attrNames requests)}; do
              file="${keys}/$name"
              if [[ ! -e "$file" ]]; then
                ${pkgs.openssl}/bin/openssl rand -hex 48 | ${pkgs.systemd}/bin/systemd-creds encrypt --with-key=host --name="$name" - "$file.new"
                mv -T "$file.new" "$file"
              fi
            done
          '';
        };
      }
    ]
  ));
}
