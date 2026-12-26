{
  inputs,
  lib,
  self,
  ...
}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (import ../lib/theme.nix self.theme) colors;
    defaultOptions = "--info inline --border rounded --height 40% --layout reverse";
  in {
    packages = {
      fzf = inputs.wrappers.lib.wrapPackage {
        inherit pkgs;
        package = pkgs.fzf;
        runtimeInputs = [pkgs.fd];
        passthru = {inherit defaultOptions;};
        preHook = ''
          export FZF_DEFAULT_COMMAND="''${FZF_DEFAULT_COMMAND-fd --type f}"
          export FZF_DEFAULT_OPTS="''${FZF_DEFAULT_OPTS-${defaultOptions}}"
        '';
      };

      fzf-history = inputs.wrappers.lib.wrapPackage {
        inherit pkgs;
        package = pkgs.fzf;
        flags = {
          "--info" = "inline";
          "--border" = "rounded";
          "--border-label" = " History ";
          "--height" = "75%";
          "--layout" = "reverse";
          "--padding" = "1,2";
          "--prompt" = "History ❯ ";
          "--color" = builtins.concatStringsSep "," [
            "bg:${colors.background}"
            "fg:${colors.text}"
            "bg+:${colors.surface}"
            "fg+:${self.theme.base07}"
            "hl:${self.theme.base0B}"
            "hl+:${self.theme.base0B}"
            "border:${colors.muted}"
            "header:${self.theme.base04}"
            "info:${colors.muted}"
            "pointer:${colors.primary}"
            "marker:${colors.primary}"
            "prompt:${colors.primary}"
            "spinner:${colors.primary}"
            "separator:${colors.selection}"
            "preview-bg:${colors.background}"
            "preview-fg:${colors.text}"
          ];
        };
      };

      fzf-files = inputs.wrappers.lib.wrapPackage {
        inherit pkgs;
        package = pkgs.fzf;
        runtimeInputs = [pkgs.fd self'.packages.bat];
        env.FZF_DEFAULT_COMMAND = "fd --type f";
        flags = {
          "--preview" = "bat --paging=never --style=numbers --color=always --line-range :500 -- {}";
          "--layout" = "default";
          "--popup" = "center,75%,90%";
          "--bind" = "enter:become($EDITOR {})";
        };
      };
    };
  };
}
