{
  config,
  lib,
  ...
}: let
  cfg = config.features.deploy-rs.server;
  operator = config.preferences.user.name;
  sources = cfg.lanNetworks ++ lib.optionals config.services.tailscale.enable ["100.64.0.0/10" "fd7a:115c:a1e0::/48"];
  octet = "(0|[1-9][0-9]?|1[0-9]{2}|2[0-4][0-9]|25[0-5])";
  private = "(10[.]${octet}|172[.](1[6-9]|2[0-9]|3[01])|192[.]168)";
  hash = "[0-9a-z]{32}";
  activation = "/nix/store/${hash}-activatable-nixos-system-${config.system.name}-[^/]+/activate-rs";
in {
  options.features.deploy-rs.server.lanNetworks = lib.mkOption {
    type = lib.types.listOf (lib.types.strMatching "${private}[.]${octet}[.]${octet}/(1[6-9]|2[0-9]|3[0-2])");
    default = [];
    description = "Private IPv4 LAN prefixes (/16 to /32) allowed to use the Tai Lung deployment key.";
  };

  config = {
    features.deploy-rs.server = {
      user = "deploy";
      enable = cfg.authorizedKeys != [] && sources != [];
    };
    assertions = [
      {
        assertion = cfg.user == "deploy" && cfg.user != operator && !cfg.passwordlessSudo;
        message = "Tai Lung requires a separate deploy account without blanket passwordless sudo.";
      }
      {
        assertion = !cfg.enable || (cfg.authorizedKeys != [] && sources != [] && !lib.any (flag: lib.elem flag ["--ssh" "--ssh=true"]) config.services.tailscale.extraSetFlags);
        message = "Tai Lung deploy requires dedicated keys, private networks and OpenSSH authentication.";
      }
    ];
    users.users.${cfg.user} = lib.mkIf cfg.enable {
      isNormalUser = true;
      hashedPassword = "!";
    };
    services.openssh = {
      settings.DenyUsers = lib.mkIf (!cfg.enable) [cfg.user];
      extraConfig = lib.mkIf cfg.enable (lib.mkAfter ''
        Match User ${cfg.user}
          AllowUsers ${lib.concatMapStringsSep " " (network: "${cfg.user}@${network}") sources}
          AuthenticationMethods publickey
          AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u
          DisableForwarding yes
          PermitTTY no
        Match all
      '');
    };
    security.sudo.extraRules = lib.optional cfg.enable {
      users = [cfg.user];
      runAs = "root";
      commands =
        map (command: {
          inherit command;
          options = ["NOPASSWD" "NOSETENV"];
        }) [
          "^${activation}$ ^(activate|wait|revoke) .+$"
          "/run/current-system/sw/bin/rm ^/tmp/deploy-rs-canary-${hash}$"
        ];
    };
  };
}
