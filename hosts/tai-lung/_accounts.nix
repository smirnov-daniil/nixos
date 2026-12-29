{
  config,
  lib,
  pkgs,
  ...
}: let
  admin = config.features.user-account.name;
  deploy = config.features.deploy-rs.server;
  keys = import ./_ssh-keys.nix {inherit lib;};
  selected = keys.resolve config.access.sshKeys;
  authorized = user: config.users.users.${user}.openssh.authorizedKeys;
  gitCfg = config.sanctum.git;
  accounts = [admin "operator"] ++ lib.optional deploy.enable deploy.user ++ lib.optional gitCfg.enable "git";
in {
  options.access.sshKeys = lib.mkOption {
    type = lib.types.attrsOf (lib.types.listOf lib.types.str);
    description = "Public key names for each Tai Lung account.";
  };
  config = {
    users.users = {
      ${admin} = {
        openssh.authorizedKeys.keys = selected.admin;
        # hashedPasswordFile = "/persist/passwd";
        # initialPassword = "12345";
      };
      ${deploy.user} = lib.mkIf deploy.enable {
        isNormalUser = true;
        hashedPassword = "!";
      };
      operator = {
        isNormalUser = true;
        hashedPassword = "!";
        homeMode = "0700";
        openssh.authorizedKeys.keys = selected.operator;
      };
    };
    features.deploy-rs.server.authorizedKeys = selected.deploy;
    sanctum.git.authorizedKeys = selected.git;
    assertions = [
      {
        assertion = lib.allUnique [admin deploy.user "operator" "git"];
        message = "Tai Lung requires four separate accounts for administration, deployment, operations and Git.";
      }
      {
        assertion =
          lib.all (name: (authorized name).keyFiles == []) accounts
          && (authorized admin).keys != []
          && (!deploy.enable || (authorized deploy.user).keys == deploy.authorizedKeys)
          && (!gitCfg.enable || (authorized "git").keys == gitCfg.authorizedKeys)
          && keys.distinct {
            admin = (authorized admin).keys;
            deploy = deploy.authorizedKeys;
            operator = (authorized "operator").keys;
            git = gitCfg.authorizedKeys;
          };
        message = "Tai Lung requires a recovery key and dedicated Ed25519 keys for each account.";
      }
    ];
    environment = {
      editorPackage = lib.mkDefault pkgs.kakoune;
      sessionVariables.EDITOR = baseNameOf (lib.getExe config.environment.editorPackage);
      systemPackages = with pkgs; [
        ghostty.terminfo
        git
        jujutsu
        jjui
        config.environment.editorPackage
      ];
    };
  };
}
