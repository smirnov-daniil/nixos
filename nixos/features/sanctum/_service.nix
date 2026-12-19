name: define: {
  inputs,
  self,
  ...
}: {
  flake.nixosModules."sanctum-${name}" = {
    config,
    lib,
    pkgs,
    ...
  }: let
    inherit (config) sanctum;
    cfg = sanctum.${name};
    mkModule = {
      key ? "sanctum-${name}",
      imports ? [],
      description ? name,
      options ? {},
      registry ? null,
      config,
    }: {
      inherit key;
      imports = [self.nixosModules.sanctum-core] ++ imports;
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
