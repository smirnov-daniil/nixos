{
  lib,
  prowlarr,
  musicFetch,
}: let
  select = field: keys: let
    unknown = builtins.filter (key: !builtins.hasAttr key prowlarr.indexers) keys;
  in
    assert lib.assertMsg (lib.allUnique keys) "${field}: duplicate Prowlarr indexer";
    assert lib.assertMsg (unknown == []) "${field}: unknown Prowlarr indexers: ${lib.concatStringsSep ", " unknown}"; keys;
in {
  albums = lib.concatMap (key: prowlarr.indexers.${key}) (select "musicFetch.albumIndexers" musicFetch.albumIndexers);
  flareSolverr = select "prowlarr.flareSolverrIndexers" prowlarr.flareSolverrIndexers;
}
