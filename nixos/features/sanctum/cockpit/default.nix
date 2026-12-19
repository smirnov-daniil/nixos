import ../_service.nix "cockpit" ({
  cfg,
  lib,
  name,
  sanctum,
  ...
}: {
  description = "Cockpit web console behind nginx (system login through PAM)";
  options = {
    port = lib.mkOption {
      type = lib.types.port;
      default = 9090;
      description = "Cockpit socket port; the module does not open it in the firewall.";
    };
    domain = lib.mkOption {
      type = lib.types.str;
      default = "${name}.${sanctum.domain}";
      description = "Public name of the console";
    };
  };

  registry = {
    inherit (cfg) domain port;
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
