import ../_service.nix "git" ({
  cfg,
  config,
  lib,
  pkgs,
  self,
  ...
}: let
  inherit (config.features.mesh) link;
  home = "/var/lib/git";
  repositories = map (name: "${name}.git") cfg.repositories;
  commands = lib.concatMap (repo: ["git-upload-pack '${repo}'" "git-receive-pack '${repo}'"]) repositories;
  shell = pkgs.writeShellScriptBin "sanctum-git-shell" ''
    set -eu
    [[ $# == 2 && $1 == -c && $2 == git-only ]] || exit 1
    export PATH=${lib.makeBinPath [pkgs.git]}
    cd ${home}
    case "''${SSH_ORIGINAL_COMMAND:-}" in
      ${lib.concatMapStringsSep "\n" (cmd: "${lib.escapeShellArg cmd}) exec git-shell -c ${lib.escapeShellArg cmd} ;;") commands}
      *) exit 1 ;;
    esac
  '';
in {
  imports = [self.modules.nixos.mesh-tailscale];
  description = "Secondary bare Git repositories over OpenSSH on the private mesh";
  options = {
    repositories = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[a-zA-Z0-9][a-zA-Z0-9_-]*");
      default = [];
      description = "Repository names without the .git suffix. Removing a name revokes access but keeps the repository.";
    };
    authorizedKeys = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "ssh-ed25519 [A-Za-z0-9+/]+=*( [^\r\n]+)?");
      default = [];
      description = "Ed25519 public keys with read and write access to every listed repository.";
    };
  };
  config = {
    users.groups.git = {};
    users.users.git = {
      inherit home;
      group = "git";
      isSystemUser = true;
      shell = "${shell}/bin/sanctum-git-shell";
      hashedPassword = "!";
      openssh.authorizedKeys.keys = cfg.authorizedKeys;
    };
    services.openssh = {
      settings.DenyUsers = lib.mkIf (link == null) ["git"];
      extraConfig = lib.mkIf (link != null) (lib.mkAfter ''
        Match User git
          AllowUsers ${lib.concatMapStringsSep " " (prefix: "git@${prefix}") link.prefixes}
          AuthenticationMethods publickey
          AuthorizedKeysFile /etc/ssh/authorized_keys.d/%u
          DisableForwarding yes
          PermitTTY no
          PermitUserRC no
          ForceCommand git-only
        Match all
      '');
    };
    systemd.tmpfiles.rules = ["d ${home} 0750 root git -"] ++ map (repo: "d ${home}/${repo} 0700 git git -") repositories;
    systemd.services.sanctum-git-init = {
      description = "Initialize missing bare Git repositories";
      wantedBy = ["multi-user.target"];
      after = ["systemd-tmpfiles-setup.service"];
      before = ["sshd.service"];
      path = [pkgs.git];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = "git";
        Group = "git";
        WorkingDirectory = home;
        UMask = "0077";
        ProtectSystem = "strict";
        ReadWritePaths = [home];
        ProtectHome = true;
        PrivateNetwork = true;
        NoNewPrivileges = true;
      };
      script = ''
        shopt -s nullglob dotglob
        for repo in ${lib.escapeShellArgs repositories}; do
          files=("$repo"/*)
          if (( ''${#files[@]} == 0 )); then
            git init --bare --initial-branch=master "$repo"
          else
            test "$(git --git-dir="$repo" rev-parse --is-bare-repository)" = true
          fi
        done
      '';
    };
  };
})
