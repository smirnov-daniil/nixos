{deployFrom}: {
  config,
  lib,
  ...
}: let
  cfg = config.features.deploy-rs.server;
  admin = config.preferences.user.name;
  account = config.users.users.operator;
  keys = account.openssh.authorizedKeys.keys;
  login = keys != [] && sources != [];
  denied = lib.optional (!cfg.enable) cfg.user ++ lib.optional (!login) "operator";
  privateLogin = user: ''
    Match User ${user}
      AllowUsers ${lib.concatMapStringsSep " " (network: "${user}@${network}") sources}
      AuthenticationMethods publickey
      AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u
      DisableForwarding yes
      ${lib.optionalString (user == cfg.user) "PermitTTY no"}
    Match all
  '';
  inherit (config.features.mesh) link;
  sources = import ./_ssh-sources.nix {
    inherit lib link deployFrom;
    inherit (cfg) lanNetworks;
  };
  octet = "(0|[1-9][0-9]?|1[0-9]{2}|2[0-4][0-9]|25[0-5])";
  private = "(10[.]${octet}|172[.](1[6-9]|2[0-9]|3[01])|192[.]168)";
in {
  options.features.deploy-rs.server.lanNetworks = lib.mkOption {
    type = lib.types.listOf (lib.types.strMatching "${private}[.]${octet}[.]${octet}/(1[6-9]|2[0-9]|3[0-2])");
    default = [];
    description = "Private IPv4 LAN prefixes (/16 to /32) allowed to access deployment and Sanctum operations on Tai Lung.";
  };

  config = {
    features.deploy-rs.server = {
      user = "deploy";
      enable = cfg.authorizedKeys != [] && sources != [];
    };
    assertions = [
      {
        assertion = admin != "operator" && account.extraGroups == [] && account.hashedPassword == "!";
        message = "Tai Lung requires a separate unprivileged operator.";
      }
      {
        assertion = cfg.user == "deploy" && cfg.user != admin;
        message = "Tai Lung requires a separate deploy account.";
      }
      {
        assertion = !cfg.enable || (cfg.authorizedKeys != [] && sources != []);
        message = "Tai Lung deploy requires dedicated keys and private networks.";
      }
    ];
    services.openssh = {
      settings.DenyUsers = lib.mkIf (denied != []) denied;
      extraConfig = lib.mkAfter (lib.optionalString cfg.enable (privateLogin cfg.user) + lib.optionalString login (privateLogin "operator"));
    };
  };
}
