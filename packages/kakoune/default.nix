{
  inputs,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    settings = import ../_editor-settings.nix self.theme;
    inherit (settings) colors nix;
    kakrc = builtins.toFile "kakrc" (import ./kakrc.nix {
      inherit (pkgs) lib;
      inherit settings;
    });
    c = (import ../../lib/theme.nix self.theme).rgb;
    clipboard = pkgs.writeShellApplication {
      name = "kak-clipboard";
      runtimeInputs = [pkgs.wl-clipboard pkgs.xclip];
      text = builtins.readFile ./clipboard.sh;
    };

    # base16 -> kakoune faces, generated from theme.nix (self.theme).
    colorscheme = pkgs.writeText "flake.kak" ''
      # builtin ui faces
      face global Default ${c colors.text},${c colors.background}
      face global PrimarySelection default,${c colors.selection}
      face global SecondarySelection default,${c colors.selection}+d
      face global PrimaryCursor ${c "base00"},${c "base05"}
      face global SecondaryCursor ${c "base00"},${c "base04"}
      face global PrimaryCursorEol ${c "base00"},${c "base0C"}
      face global SecondaryCursorEol ${c "base00"},${c "base0C"}+d
      face global LineNumbers ${c colors.lineNumber},${c colors.background}
      face global LineNumberCursor ${c "base05"},${c "base01"}
      face global LineNumbersWrapped ${c "base01"},${c "base00"}
      face global MenuForeground ${c "base01"},${c "base04"}
      face global MenuBackground ${c "base05"},${c "base01"}
      face global MenuInfo ${c "base04"}
      face global Information ${c "base05"},${c "base01"}
      face global Error ${c colors.error},default
      face global StatusLine ${c "base04"},${c "base01"}
      face global StatusLineMode ${c "base0D"},${c "base01"}+b
      face global StatusLineInfo ${c "base0C"},${c "base01"}
      face global StatusLineValue ${c "base0B"},${c "base01"}
      face global StatusCursor ${c "base00"},${c "base05"}
      face global Prompt ${c "base0A"},${c "base01"}
      face global MatchingChar ${c "base0A"}+u
      face global Whitespace ${c colors.whitespace}+f
      face global WhitespaceIndent ${c colors.whitespace}+f
      face global BufferPadding ${c "base03"},${c "base00"}

      # code
      face global value ${c "base09"}
      face global type ${c colors.type}
      face global variable ${c colors.variable}
      face global module ${c "base0A"}
      face global function ${c colors.function}
      face global string ${c colors.string}
      face global keyword ${c colors.keyword}
      face global operator ${c colors.operator}
      face global attribute ${c colors.attribute}
      face global comment ${c colors.comment}+i
      face global documentation ${c "base03"}+i
      face global meta ${c "base0E"}
      face global builtin ${c "base09"}

      # markup
      face global title ${c "base0D"}+b
      face global header ${c "base0D"}
      face global mono ${c "base0B"}
      face global block ${c "base0B"}
      face global link ${c "base09"}+u
      face global bullet ${c "base08"}
      face global list ${c "base08"}

      # kakoune-lsp
      face global DiagnosticError default,default,${c colors.error}+c
      face global DiagnosticWarning default,default,${c colors.warning}+c
      face global DiagnosticInfo default,default,${c colors.info}+c
      face global DiagnosticHint default,default,${c colors.hint}+c
      face global InlayDiagnosticError ${c colors.error}+i
      face global InlayDiagnosticWarning ${c colors.warning}+i
      face global InlayDiagnosticInfo ${c colors.info}+i
      face global InlayDiagnosticHint ${c colors.hint}+i
      face global LineFlagError ${c colors.error}
      face global LineFlagWarning ${c colors.warning}
      face global LineFlagInfo ${c colors.info}
      face global LineFlagHint ${c colors.hint}
      face global InlayHint ${c colors.inlayHint}+i
      face global InlayCodeLens ${c "base03"}
      face global Reference default,${c "base02"}
      face global ReferenceBind default,${c "base02"}+u
    '';

    configDir = pkgs.runCommand "kakoune-config" {} ''
      install -Dm444 ${kakrc} $out/kakrc
      install -Dm444 ${./qml.kak} $out/qml.kak
      install -Dm444 ${./surround.kak} $out/surround.kak
      install -Dm444 ${./jj-diff.kak} $out/jj-diff.kak
      install -Dm444 ${colorscheme} $out/colors/flake.kak
    '';

    fzf = pkgs.kakounePlugins.kak-fzf.overrideAttrs (old: {
      patches = (old.patches or []) ++ [./fzf-path.patch];
    });
    kakoune = pkgs.kakoune.override {
      plugins = with pkgs.kakounePlugins; [
        auto-pairs-kak
        fzf
      ];
    };
  in {
    # Terminal editor.
    packages.kakoune = inputs.wrappers.lib.wrapPackage {
      inherit pkgs;
      package = kakoune;
      runtimeInputs = [
        # lsp
        pkgs.kakoune-lsp
        pkgs.${nix.server}
        pkgs.${nix.formatter}
        pkgs.clang-tools
        pkgs.marksman
        pkgs.tinymist
        pkgs.typstyle
        pkgs.typescript-language-server
        pkgs.vscode-langservers-extracted
        pkgs.kdePackages.qtdeclarative # qmlls

        # pickers and vcs gutter
        pkgs.fzf
        self'.packages.rex
        pkgs.fd
        pkgs.ripgrep
        self'.packages.bat
        pkgs.gawk
        pkgs.diffutils
        pkgs.perl
        clipboard
        self'.packages.git
        self'.packages.jujutsu
      ];
      env.KAKOUNE_CONFIG_DIR = "${configDir}";
    };
  };
}
