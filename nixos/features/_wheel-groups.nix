{
  config,
  lib,
}:
["wheel"] ++ lib.optional config.networking.networkmanager.enable "networkmanager"
