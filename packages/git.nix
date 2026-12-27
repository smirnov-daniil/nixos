{
  inputs,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    git = fullname:
      (inputs.wrappers.wrapperModules.git.apply ({config, ...}: {
        inherit pkgs;
        passthru.withFullname = git;
        configFile.path = pkgs.writeText "gitconfig" (
          lib.generators.toGitINI config.settings
          + "\n"
          + lib.generators.toGitINI {include.path = "/etc/gitconfig";}
        );
        env = lib.mkForce {};
        package = lib.mkForce (pkgs.git.overrideAttrs (previous: {
          makeFlags = previous.makeFlags ++ ["ETC_GITCONFIG=${config.configFile.path}"];
        }));
        settings = {
          user.name = fullname;
          alias = {
            ci = "commit";
            st = "status --short --branch";
            co = "checkout";
            br = "branch";
            sw = "switch";
            lg = "log --oneline --graph --decorate --all";
            dw = "diff --color-words";
            sh = "show --color-words";

            delim = "^";
            log0 = "log --all --graph --abbrev-commit --color --decorate --format=format:'^%C(bold blue)%h%C(reset)^%C(bold green)%<(15,trunc)%ar%C(reset)^%C(dim white)%<(22,trunc)%an^%C(auto)%<(15,trunc)%d^%C(white)%s%C(reset)'";
            log1 = "log --all --graph --abbrev-commit --color --decorate --format=format:'^%C(bold blue)%h%C(reset)  >^%C(bold cyan)%<(30,trunc)%aD%C(reset)^%C(bold green)%<(22,trunc)(%ar)%C(reset)^%C(auto)%D%C(reset)%n^%<(7,trunc)%x20^%C(dim white)%<(30,trunc)%ae^%<(22,trunc)(%an)%C(reset)  <^%C(white)%s%C(reset)'";
            log2 = "log --all --graph --date='format:%Y-%m-%d %H:%M:%S' --color --decorate=short --pretty=format:'^%C(bold dim white)%ad%C(reset)^%C(bold dim cyan)%<(19,trunc)%an%C(reset)^%C(bold cyan)%h%C(reset)^%C(auto)%D%C(reset)%n^%C(dim white)%<(19,trunc)%ar%C(reset)^%C(dim cyan)%<(19,trunc)%ae%C(reset)^%C(bold white)Commit:%C(reset)^%C(white)%s%C(reset)%n'";
            tab = "!bash -c '{ git $@; echo; } | column -t -s $(git config alias.delim); ' \"git-tab\"";

            l = "!f() { git $@ | column -t -s $(git config alias.delim) | less -SRF; }; f";
            l0 = "l log0";
            l1 = "l log1";
            l2 = "l log2";
          };

          branch.sort = "-committerdate";
          column.ui = "auto";
          pull.rebase = true;
          push.autoSetupRemote = true;
          diff = {
            algorithm = "histogram";
            colorMoved = "plain";
            mnemonicPrefix = true;
            renames = true;
          };
          fetch.prune = true;
          init.defaultBranch = "master";
        };
      })).wrapper;
  in {
    packages.git = git (import ../profiles/author.nix).fullname;
  };
}
