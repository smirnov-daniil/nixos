{
  sshKeys,
  wheel,
}: {
  config,
  lib,
  pkgs,
  ...
}: let
  admin = config.preferences.user.name;
  deploy = config.features.deploy-rs.server;
  keys = import ./_ssh-keys.nix {inherit lib;};
  selected = keys.resolve sshKeys;
  authorized = user: config.users.users.${user}.openssh.authorizedKeys;
  gitCfg = config.sanctum.git;
  accounts = [admin "operator"] ++ lib.optional deploy.enable deploy.user ++ lib.optional gitCfg.enable "git";
in {
  users.users = {
    ${admin} = {
      extraGroups = lib.optionals wheel (import ../../nixos/features/_wheel-groups.nix {inherit config lib;});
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
    sessionVariables.EDITOR = "kak";
    systemPackages = with pkgs; [
      ghostty.terminfo
      git
      jujutsu
      jjui
      kakoune
    ];
  };
}
