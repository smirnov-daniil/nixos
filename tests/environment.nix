{
  self,
  inputs,
  ...
}: {
  perSystem = {
    pkgs,
    lib,
    system,
    self',
    ...
  }: let
    inherit (self') packages;
    bundle = import ../packages/environment/_bundle.nix {
      inherit pkgs packages;
      inherit (import ../profiles/author.nix) fullname;
      inherit (inputs.wrappers.lib) wrapPackage;
    };
    systemConfig = modules:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules =
          [
            {
              boot.isContainer = true;
              system.stateVersion = "25.11";
            }
          ]
          ++ modules;
      }).config;
    evaluate = options: systemConfig [self.modules.nixos.environment {features.environment.enable = true;} options];
    installedTools = cfg: lib.filter (package: lib.elem package bundle.tools) cfg.environment.systemPackages;
    baseline = installedTools (systemConfig []);
    standard = evaluate {};
    alice = evaluate {
      preferences.user.name = "alice";
      users.users.alice.extraGroups = lib.mkDefault ["video"];
    };
    bash = evaluate {
      preferences.user.name = "alice";
      environment.bundleShell = pkgs.bashInteractive;
    };
    custom = evaluate {environment.shellPackage = pkgs.bashInteractive;};
    login = standard.users.users.ds2.shell;
    zsh = packages.environment.override {shell = packages.zsh;};
    alternate = bash.users.users.alice.shell;
    helixShell =
      (evaluate {
        environment = {
          bundleShell = packages.zsh;
          editorPackage = packages.helix;
        };
      }).environment.shellPackage;
    probeShell =
      (evaluate {
        environment.bundleShell = packages.zsh;
        environment.editorPackage = pkgs.writeShellScriptBin "record-editor" ''
          test "$#" -eq 1 || exit 1
          printf '%s\n' "$1" > "$HOME/editor-argument"
          if test -f "$1"; then
            cp "$1" "$HOME/editor-buffer"
          fi
        '';
      }).environment.shellPackage;
    buildFixture = pkgs.writeShellScriptBin "nix" ''
      test "$*" = "build .#fixture --no-link --print-out-paths" || exit 1
      printf '%s\n' "$HOME/build result"
    '';
    zshIntegrations = [packages.fzf pkgs.zoxide packages.oh-my-posh];
    zshTools = lib.subtractLists zshIntegrations bundle.tools;
    probe = pkgs.writeText "environment-probe" ''
      set -eu
      test "$EDITOR" = ${lib.getExe packages.environment.editor}
      test "$MANPAGER" = ${lib.getExe packages.bat-man-pager}
      test "$MANROFFOPT" = -c
      command -v pi
      command -v rex
      command -v jj
      if test -n "''${ZSH_VERSION-}"; then
        case ":$PATH:" in
          *":${lib.getBin packages.fzf}/bin:"*":${lib.makeBinPath [pkgs.zoxide packages.oh-my-posh]}:"*":${lib.makeBinPath zshTools}:"*) ;;
          *) echo "Unexpected Zsh integration or tool order" >&2; exit 1 ;;
        esac
      else
        case ":$PATH:" in
          *":${lib.makeBinPath bundle.tools}:"*) ;;
          *) echo "Unexpected Bash tool order" >&2; exit 1 ;;
        esac
      fi
    '';
  in {
    checks.editor-choice =
      pkgs.runCommand "editor-choice" {
        nativeBuildInputs = [(pkgs.python3.withPackages (ps: [ps.pyte]))];
      } ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME/.local/bin"
        ln -s ${lib.getExe buildFixture} "$HOME/.local/bin/nix"
        ${lib.getExe probeShell} -c 'nix-check-bin .#fixture'
        test "$(< "$HOME/editor-argument")" = "$HOME/build result/bin"
        ${lib.getExe helixShell} -ic '
          [[ "$EDITOR" = ${lib.getExe packages.helix} ]] &&
          [[ "$(bindkey ^X^E)" = *edit-command-line ]] &&
          [[ "$aliases[f]" = ${lib.getExe packages.fzf-files} ]]
        '
        cp ${./packages/rex/test_session.py} rex_fixture.py
        cp ${./packages/helix.py} helix.py
        python3 helix.py ${lib.getExe packages.rex} ${lib.getExe packages.rex-tui} \
          ${lib.getExe pkgs.bash} ${lib.getExe helixShell} ${lib.getExe packages.helix} ${lib.getExe probeShell}
        touch "$out"
      '';

    checks.environment-bundle = assert login.drvPath == packages.environment.drvPath;
    assert alice.users.users.alice.shell.drvPath == login.drvPath;
    assert !(alice.users.users ? ds2);
    assert !alice.programs.nh.enable;
    assert alice.users.users.alice.extraGroups == ["video"];
    assert alternate.drvPath == (packages.environment.override {shell = pkgs.bashInteractive;}).drvPath;
    assert helixShell.drvPath == (zsh.override {editor = packages.helix;}).drvPath;
    assert custom.users.users.ds2.shell == pkgs.bashInteractive;
    assert bash.users.users.alice.packages == [];
    assert installedTools alice == baseline;
    assert installedTools bash == baseline;
    assert zsh.shellPath == "/bin/zsh" && alternate.shellPath == "/bin/bash";
    assert bundle.completions.drvPath == packages.completions.drvPath;
      pkgs.runCommand "environment-bundle" {} ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        test -d ${packages.completions}/share/zsh/site-functions
        ${zsh}/bin/zsh -c 'test -n "$ZSH_VERSION" && . ${probe}'
        ${alternate}/bin/bash -c 'test -n "$BASH_VERSION" && . ${probe}'
        touch "$out"
      '';
  };
}
