name: define: {
  inputs,
  self,
  ...
}: {
  sanctumServiceNames = [name];
  flake.nixosModules."sanctum-${name}" = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (config) sanctum;
    cfg = sanctum.${name};
    registryAlias = field:
      lib.doRename {
        from = ["sanctum" name field];
        to = ["sanctum" "services" name field];
        condition = cfg.enable;
        visible = true;
        warn = false;
        use = lib.id;
      };
    mkModule = {
      imports ? [],
      description ? name,
      options ? {},
      registry ? null,
      config,
    }: {
      imports =
        [self.nixosModules.sanctum-core]
        ++ imports
        ++ lib.optionals (registry != null) (map registryAlias (["domain" "allowedNetworks"] ++ lib.optional (registry ? port) "port"));
      options.sanctum.${name} = options // {enable = lib.mkEnableOption description;};
      config = lib.mkIf cfg.enable (lib.mkMerge (
        [config]
        ++ lib.optional (registry != null) {
          sanctum.services.${name} = {enable = true;} // registry;
        }
      ));
    };
  in
    mkModule (define {
      inherit cfg config inputs lib name pkgs sanctum self;
      http = import ./_http.nix {inherit lib sanctum;};
    });
}
