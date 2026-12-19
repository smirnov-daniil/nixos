{
  config,
  lib,
  pkgs,
  ...
}: let
  requests = config.sanctum.generatedCredentials;
  state = "tai-media-keys";
  keys = config.sanctum.credentialDirectory;
  generator = "${state}.service";
  consumers = name: units:
    lib.genAttrs units (_: {
      requires = [generator];
      after = [generator];
      serviceConfig.LoadCredentialEncrypted = ["${name}:${keys}/${name}"];
    });
in {
  options.sanctum.credentialDirectory = lib.mkOption {
    internal = true;
    readOnly = true;
    type = lib.types.str;
    default = "/var/lib/${state}";
  };
  options.sanctum.generatedCredentials = lib.mkOption {
    internal = true;
    type = lib.types.attrsOf (lib.types.listOf lib.types.nonEmptyStr);
    default = {};
  };

  config.systemd.services = lib.mkIf (requests != {}) (lib.mkMerge (
    lib.mapAttrsToList consumers requests
    ++ [
      {
        ${state} = {
          unitConfig.ConditionPathExists = config.sanctum.media.requiredPaths or [];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            StateDirectory = state;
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
