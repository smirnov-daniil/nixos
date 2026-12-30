{
  inputs,
  self,
  lib,
  ...
}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (import ../lib/theme.nix self.theme) colors;
    inherit
      (import ./environment/_bundle.nix {
        inherit pkgs;
        inherit (self') packages;
        inherit (inputs.wrappers.lib) wrapPackage;
      })
      completions
      ;
    histdb = pkgs.zsh-histdb.overrideAttrs (old: {
      version = "0-unstable-2026-09-18";
      src = pkgs.fetchFromGitHub {
        owner = "larkery";
        repo = "zsh-histdb";
        rev = "27b719a993414321135ddaf73f9a4ecf785bd8c5";
        hash = "sha256-w1HsIkhsB6iG6yFBpiNcyXPiuPprkoQ49wO1jfWRExs=";
      };
      patches = (old.patches or []) ++ [./zsh/histdb-fzf.patch];
      postPatch =
        old.postPatch
        + ''
          substituteInPlace histdb-fzf.zsh \
            --replace-fail 'sqlite3 -batch' '${lib.getExe pkgs.sqlite} -batch' \
            --replace-fail 'zsh -fc' '${lib.getExe pkgs.zsh} -fc' \
            --replace-fail 'FZF_DEFAULT_OPTS_FILE= fzf' 'FZF_DEFAULT_OPTS_FILE= ${lib.getExe self'.packages.fzf-history}' \
            --replace-fail '| awk ' '| ${lib.getExe pkgs.gawk} ' \
            --replace-fail 'mktemp -d' '${pkgs.coreutils}/bin/mktemp -d' \
            --replace-fail 'command rm -rf' 'command ${pkgs.coreutils}/bin/rm -rf'
        '';
      postInstall =
        (old.postInstall or "")
        + ''
          install -Dt "$out/share/zsh-histdb" histdb-fzf.zsh
        '';
    });
  in {
    packages.zsh =
      (inputs.wrappers.wrapperModules.zsh.apply {
        inherit pkgs;
        extraPackages = lib.mkForce [];
        settings = {
          shellAliases = {
            ".." = "cd ..";
            "x" = "eza --group-directories-first --icons=always --git --color=always";
            "c" = "clear";
            "f" = "${self'.packages.fzf-files}/bin/fzf";
            "n" = "nh os switch";
          };
          completion = {
            enable = true;
            extraCompletions = true;
            colors = true;
            fuzzySearch = true;
            init = lib.mkForce ''
              path+=(${lib.concatMapStringsSep " " (tool: "${lib.getBin tool}/bin") [
                self'.packages.fzf
                pkgs.fzf-zsh-plugin
                pkgs.zoxide
                self'.packages.oh-my-posh
                pkgs.devenv
                pkgs.sqlite
                pkgs.nix-zsh-completions
              ]})
              _flake_ctrl_t="''${FZF_CTRL_T_COMMAND-${lib.getExe pkgs.fd} --type f}"
              _flake_fzf_opts="''${FZF_DEFAULT_OPTS-${self'.packages.fzf.defaultOptions}}"
              typeset -gaU fpath _flake_bundle_sources _flake_bundle_fpath
              _flake_bundle_marker=${self'.packages.shell-completions}/bin
              _flake_bundle_sources=($(<${completions}/sources))
              _flake_bundle_fpath=(${completions}/share/zsh/{site-functions,vendor-completions}(N-/))
              fpath=($_flake_bundle_fpath ${pkgs.zsh-completions}/share/zsh/site-functions $fpath)
              _flake_compinit() {
                autoload -Uz compinit
                compinit -i -D -d /dev/null
                local mapping
                for mapping in exa=eza batfd=fd batman=man battail=tail; do
                  (( $+_comps[''${mapping%%=*}] )) || compdef "$mapping"
                done
                compdef -n _files $(<${completions}/commands)
                typeset -gA _flake_auto_comps
                _flake_auto_comps=("''${(@kv)_comps}")
              }
              _flake_compinit
            '';
          };
          autoSuggestions = {
            enable = true;
            highlight = "fg=${colors.muted}";
          };
          history = {
            share = true;
            append = true;
            findNoDups = true;
            ignoreAllDups = true;
            ignoreSpace = true;
          };
        };
        ".zshenv".content = ''
          if [ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]; then
            _flake_path=$PATH
            . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
            PATH=$_flake_path:$PATH
            unset _flake_path
          fi
          typeset -U path
          (( ''${path[(Ie)$HOME/.local/bin]} )) || path=($HOME/.local/bin $path)
        '';
        extraRC = ''
          source <(${lib.getExe self'.packages.fzf} --zsh)
          eval "$(${lib.getExe self'.packages.oh-my-posh} init zsh)"
          eval "$(${lib.getExe pkgs.zoxide} init zsh)"
          export FZF_DEFAULT_OPTS=$_flake_fzf_opts FZF_CTRL_T_COMMAND=$_flake_ctrl_t
          unset _flake_fzf_opts _flake_ctrl_t
          (( $+FZF_CTRL_T_OPTS )) || export FZF_CTRL_T_OPTS="--preview '${lib.getExe self'.packages.bat} --paging=never --style=numbers --color=always --line-range :500 -- {}'"
          source ${histdb}/share/zsh-histdb/sqlite-history.zsh
          source ${histdb}/share/zsh-histdb/histdb-fzf.zsh
          bindkey '^R' _fzf_histdb_widget
          bindkey '^[r' _fzf_histdb_widget
          bindkey -M viins '^R' _fzf_histdb_widget
          autoload -Uz edit-command-line
          zle -N edit-command-line
          bindkey '^X^E' edit-command-line
          source ${pkgs.zsh-fast-syntax-highlighting}/share/zsh/plugins/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh
          source ${./zsh/project-environment.zsh}
          eval "$(${lib.getExe pkgs.devenv} hook zsh -- --no-tui)"
          # Run after devenv so newly activated package completions work now,
          # even though compinit already ran before the first prompt.
          autoload -Uz add-zsh-hook
          add-zsh-hook precmd _flake_project_completions
        '';
      }).wrapper
      // {inherit histdb completions;};
  };
}
