{
  inputs,
  minecraftVersion,
}: {
  config,
  lib,
  pkgs,
  ...
}: let
  minecraft = config.services.minecraft-servers;
  enabled = lib.filterAttrs (_: server: server.enable) minecraft.servers;
in {
  imports = [inputs.nix-minecraft.nixosModules.minecraft-servers];
  nixpkgs.overlays = [inputs.nix-minecraft.overlay];
  services.minecraft-servers.servers.minecraft-server.package = pkgs.vanillaServers."vanilla-${minecraftVersion}";
  sanctum.tcpPorts.minecraft =
    lib.optionals minecraft.enable
    (lib.mapAttrsToList (_: server: server.serverProperties.server-port or 25565) enabled);
}
