{
  config,
  lib,
  ...
}: let
  cfg = config.features.deploy-rs.server;
  admin = config.features.user-account.name;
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
  sources = lib.concatMap (name:
    if name == "lan"
    then cfg.lanNetworks
    else lib.optionals (link != null) link.prefixes)
  config.access.deployFrom;
  octet = "(0|[1-9][0-9]?|1[0-9]{2}|2[0-4][0-9]|25[0-5])";
  private = "(10[.]${octet}|172[.](1[6-9]|2[0-9]|3[01])|192[.]168)";
in {
  options.access.deployFrom = lib.mkOption {
    type = lib.types.nonEmptyListOf (lib.types.enum ["lan" "mesh"]);
    apply = names: assert lib.assertMsg (lib.allUnique names) "Duplicate access.deployFrom network."; names;
    description = "Allowed source networks for deploy and operator logins.";
  };
  options.features.deploy-rs.server.lanNetworks = lib.mkOption {
    type = lib.types.listOf (lib.types.strMatching "${private}[.]${octet}[.]${octet}/(1[6-9]|2[0-9]|3[0-2])");
    default = [];
    description = "Private IPv4 LAN prefixes (/16 to /32) allowed to access deployment and Sanctum operations on Tai Lung.";
  };

  config = {
    features.deploy-rs.server = {
      user = "deploy";
      enable = lib.mkDefault (cfg.authorizedKeys != [] && sources != []);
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
