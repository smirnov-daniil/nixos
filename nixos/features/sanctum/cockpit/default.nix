import ../_service.nix "cockpit" ({
  cfg,
  lib,
  sanctum,
  ...
}: {
  description = "Cockpit web console behind nginx (system login through PAM)";

  registry = {
    port = lib.mkDefault 9090;
    description = "System console: services, logs, reboot";
    homepage = {
      enable = true;
      name = "Cockpit";
      category = "Admin";
    };
  };

  config.services.cockpit = {
    enable = true;
    inherit (cfg) port;
    openFirewall = false;
    showBanner = false;
    allowed-origins = [sanctum.services.cockpit.url];
    settings.WebService = {
      # TLS terminates in nginx; Cockpit sees plain HTTP on loopback.
      AllowUnencrypted = true;
      ProtocolHeader = "X-Forwarded-Proto";
      ForwardedForHeader = "X-Forwarded-For";
      LoginTo = false;
    };
  };
})
