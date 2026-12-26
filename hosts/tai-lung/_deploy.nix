{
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
  keyData = key: let
    parts = builtins.match "ssh-ed25519[[:blank:]]+([^[:space:]]+)([[:blank:]]+[^[:cntrl:]]*)?" key;
  in
    if parts == null
    then null
    else builtins.head parts;
  reserved = cfg.authorizedKeys ++ config.users.users.${admin}.openssh.authorizedKeys.keys;
  privateLogin = user: ''
    Match User ${user}
      AllowUsers ${lib.concatMapStringsSep " " (network: "${user}@${network}") sources}
      AuthenticationMethods publickey
      AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u
      DisableForwarding yes
      ${lib.optionalString (user == cfg.user) "PermitTTY no"}
    Match all
  '';
  tailnet = import ../../profiles/tailscale.nix;
  sources = cfg.lanNetworks ++ lib.optionals config.services.tailscale.enable [tailnet.ipv4 tailnet.ipv6];
  octet = "(0|[1-9][0-9]?|1[0-9]{2}|2[0-4][0-9]|25[0-5])";
  private = "(10[.]${octet}|172[.](1[6-9]|2[0-9]|3[01])|192[.]168)";
  hash = "[0-9a-z]{32}";
  activation = "/nix/store/${hash}-activatable-nixos-system-${config.system.name}-[^/]+/activate-rs";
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
    sanctum.ttyd.allowedNetworks = sources;
    sanctum.homepage.allowedNetworks = sources;
    sanctum.updaterr.allowedNetworks = sources;
    assertions = [
      {
        assertion = admin != "operator" && sources != [] && account.extraGroups == [] && account.hashedPassword == "!";
        message = "Tai Lung requires a separate unprivileged operator and private terminal networks.";
      }
      {
        assertion = lib.all (key: keyData key != null && !lib.elem (keyData key) (map keyData reserved)) keys;
        message = "Use dedicated Ed25519 keys for the Tai Lung operator.";
      }
      {
        assertion = cfg.user == "deploy" && cfg.user != admin && !cfg.passwordlessSudo;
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
      settings.DenyUsers = lib.mkIf (denied != []) denied;
      extraConfig = lib.mkAfter (lib.optionalString cfg.enable (privateLogin cfg.user) + lib.optionalString login (privateLogin "operator"));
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
