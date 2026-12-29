{homeLan}: {
  config,
  lib,
  ...
}: let
  inherit (config.sanctum) media;
  admin = config.features.user-account.name;
  mediaEnabled = lib.mkDefault media.enable;
in {
  services.flaresolverr.enable = mediaEnabled;
  sanctum = {
    jellystat.enable = mediaEnabled;
    navidrome = {
      enable = mediaEnabled;
      allowedNetworks = lib.mkDefault [];
    };
    feishin = {
      enable = lib.mkDefault config.sanctum.navidrome.enable;
      allowedNetworks = lib.mkDefault [];
    };
    updaterr = {
      enable = mediaEnabled;
      encryptedLogin = "${media.stateDir}/.updaterr-qbit.cred";
    };
    media = {
      jellyfinAdmin = admin;
      yandexMusic.user = admin;
      browsec = {
        enable = mediaEnabled;
        operators = [admin];
      };
      bypass.noProxy = [homeLan.hosts.tai-lung.ip];
      musicFetch = {
        enable = lib.mkDefault (media.enable && media.bypass.provider != null && media.yandexMusic.enable);
        allowedNetworks = ["${homeLan.gateway}/32"];
      };
    };
  };
}
