{
  config,
  lib,
  name,
}: let
  inherit (config.services.postgresql) settings;
  socket = "/run/postgresql";
in {
  inherit socket;
  inhibitors = {
    "sanctum.postgresql.schema" = config.services.postgresql.package.psqlSchema;
    "sanctum.postgresql.dataDir" = config.services.postgresql.dataDir;
  };
  port = toString settings.port;
  socketCheck = {
    assertion = lib.elem socket (map lib.trim (lib.splitString "," (settings.unix_socket_directories or socket)));
    message = "sanctum.${name} needs the local PostgreSQL socket at ${socket}.";
  };
  setup = {
    enable = true;
    ensureDatabases = [name];
    ensureUsers = [
      {
        inherit name;
        ensureDBOwnership = true;
      }
    ];
  };
}
