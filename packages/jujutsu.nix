{
  inputs,
  lib,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    # defaultRevset = "present(@) | ancestors(immutable_heads()) | present(trunk())";
    defaultRevset = "all()";
    inherit (import ../profiles/author.nix) fullname;
    jjui = name:
      (self.wrappersModules.jjui.apply {
        inherit pkgs;
        extraPackages = [(jujutsu name)];
        passthru.withFullname = jjui;
        settings = {
          preview = {
            show_at_start = true;
          };
          actions = [
            {
              name = "review-tuicr";
              lua = ''
                local ids = context.checked_change_ids()
                if #ids == 0 then
                  local id = context.change_id()
                  if not id then return end
                  ids = { id }
                end
                exec_shell("${lib.getExe self'.packages.tuicr} -r '" .. table.concat(ids, " | ") .. "'")
              '';
            }
          ];
          bindings = [
            {
              key = "T";
              scope = "revisions";
              action = "review-tuicr";
              desc = "review in tuicr";
            }
          ];
        };
        flags = {
          "-r" = defaultRevset;
        };
      }).wrapper;

    jujutsu = name: let
      logCommand = ["log" "--reversed" "--no-pager" "-r" defaultRevset "-n" "20"];
    in
      (inputs.wrappers.wrapperModules.jujutsu.apply ({config, ...}: {
        inherit pkgs;
        package = lib.mkForce (import ./_jj.nix {inherit pkgs;});
        passthru.withFullname = jujutsu;
        env = lib.mkForce {
          JJ_CONFIG_SYSTEM_DEFAULTS = toString ((pkgs.formats.toml {}).generate "jujutsu.toml" config.settings);
        };
        settings = {
          user.name = name;
          aliases = {
            l = logCommand;
          };
          ui = {
            default-command = logCommand;
          };
          snapshot = {
            max-new-file-size = "15MiB";
          };
        };
      })).wrapper;
  in {
    packages = {
      jjui = jjui fullname;
      jujutsu = jujutsu fullname;
    };
  };

  flake.wrappersModules.jjui = inputs.wrappers.lib.wrapModule (
    {
      config,
      lib,
      ...
    }: let
      tomlFormat = config.pkgs.formats.toml {};
    in {
      options = {
        settings = lib.mkOption {
          inherit (tomlFormat) type;
        };
      };

      config = {
        package = config.pkgs.jjui;

        env = {
          JJUI_CONFIG_DIR = let
            generatedFile = tomlFormat.generate "config.toml" config.settings;

            configDir = config.pkgs.runCommand "jjui-config-dir" {} ''
              mkdir -p $out
              cp ${generatedFile} $out/config.toml
            '';
          in "${configDir}";
        };
      };
    }
  );
}
