{inputs}: {
  config,
  lib,
  pkgs,
  ...
}: let
  minecraft = config.services.minecraft-servers;
  enabled = lib.filterAttrs (_: server: server.enable) minecraft.servers;
in {
  imports = [inputs.nix-minecraft.nixosModules.minecraft-servers];
  options.server.minecraftVersion = lib.mkOption {
    type = lib.types.nonEmptyStr;
    description = "Version suffix of the vanilla Minecraft package.";
  };
  config.nixpkgs.overlays = [inputs.nix-minecraft.overlay];
  config.services.minecraft-servers.servers.minecraft-server.package = pkgs.vanillaServers."vanilla-${config.server.minecraftVersion}";
  config.sanctum.tcpPorts.minecraft =
    lib.optionals minecraft.enable
    (lib.mapAttrsToList (_: server: server.serverProperties.server-port or 25565) enabled);
}
