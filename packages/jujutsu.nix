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
  in {
    packages.jjui =
      (self.wrappersModules.jjui.apply {
        inherit pkgs;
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

    packages.jujutsu = let
      logCommand = ["log" "--reversed" "--no-pager" "-r" defaultRevset "-n" "20"];
    in
      (inputs.wrappers.wrapperModules.jujutsu.apply {
        inherit pkgs;
        settings = {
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
      }).wrapper;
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
