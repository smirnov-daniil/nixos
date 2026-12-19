{
  flake.nixosModules.sanctum-core = {
    config,
    lib,
    ...
  }: let
    inherit (config.services) openssh postgresql;
    listeners =
      if openssh.listenAddresses == []
      then openssh.ports
      else
        lib.concatMap (listener:
          if lib.elem listener.addr ["0.0.0.0" "127.0.0.1" "localhost" "*"]
          then
            if listener.port == null
            then openssh.ports
            else [listener.port]
          else [])
        openssh.listenAddresses;
  in {
    key = toString ./core.nix;
    imports = [./_core-options.nix];
    config.sanctum.tcpPorts = {
      openssh = lib.optionals openssh.enable (lib.unique listeners);
      postgresql = lib.optional (postgresql.enable && postgresql.settings.listen_addresses != "") postgresql.settings.port;
    };
  };
}
