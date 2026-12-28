{
  config,
  lib,
  ...
}: let
  inherit (config.sanctum.media) prowlarr musicFetch;
  validate = field: keys: let
    unknown = builtins.filter (key: !builtins.hasAttr key prowlarr.indexers) keys;
  in [
    {
      assertion = lib.allUnique keys;
      message = "${field}: duplicate Prowlarr indexer";
    }
    {
      assertion = unknown == [];
      message = "${field}: unknown Prowlarr indexers: ${lib.concatStringsSep ", " unknown}";
    }
  ];
  selection = description:
    lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [];
      inherit description;
    };
in {
  config.assertions =
    validate "prowlarr.flareSolverrIndexers" prowlarr.flareSolverrIndexers
    ++ validate "musicFetch.albumIndexers" musicFetch.albumIndexers;

  options.sanctum.media = {
    prowlarr.indexers = lib.mkOption {
      type = lib.types.attrsOf (lib.types.nonEmptyListOf lib.types.nonEmptyStr);
      default = {};
      description = "Names and aliases of existing Prowlarr indexers by key, for any content.";
    };
    prowlarr.flareSolverrIndexers = selection "Prowlarr keys for the FlareSolverr proxy tag.";
    musicFetch.albumIndexers = selection "Prowlarr keys for album searches in priority order.";
  };
}
