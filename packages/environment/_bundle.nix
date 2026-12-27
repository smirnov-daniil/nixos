{
  pkgs,
  packages,
  wrapPackage,
  fullname ? (import ../../profiles/author.nix).fullname,
  editor ? (import ./_editors.nix).default packages,
}: let
  inherit (pkgs) lib;
  tools = [
    # nix
    pkgs.alejandra
    pkgs.devenv
    pkgs.manix
    pkgs.nil
    pkgs.nixd
    pkgs.nix-inspect
    pkgs.statix
    packages.nh

    # other
    pkgs.brightnessctl
    pkgs.btop
    pkgs.cliphist
    pkgs.eza
    pkgs.fd
    pkgs.ffmpeg-full
    pkgs.file
    pkgs.glab
    pkgs.glow
    pkgs.htop
    pkgs.imagemagick
    pkgs.impala
    pkgs.imv
    pkgs.jq
    pkgs.killall
    pkgs.mcat
    pkgs.microfetch
    pkgs.openspec
    pkgs.openssl
    pkgs.p7zip
    pkgs.ripgrep
    pkgs.serie
    pkgs.sshfs
    pkgs.tree-sitter
    pkgs.unzip
    pkgs.wget
    pkgs.wiremix
    pkgs.wl-clipboard
    pkgs.wtype
    pkgs.zip
    pkgs.zoxide

    # wrapped
    packages.bat
    packages.batfd
    packages.batgrep
    packages.batman
    packages.battail
    packages.batwatch
    (import ../_bitwarden.nix {inherit pkgs;})
    packages.fzf
    (packages.git.withFullname fullname)
    packages.helix
    (packages.jjui.withFullname fullname)
    (packages.jujutsu.withFullname fullname)
    packages.kakoune
    packages.nix-check-bin
    packages.oh-my-posh
    packages.pi
    packages.rex
    packages.rex-tui
    packages.shell-completions
    packages.tuicr
    packages.tuicr-agent-review
  ];
in {
  inherit tools;
  completions = pkgs.buildEnv {
    name = "env-completions";
    paths = tools;
    pathsToLink = ["/share/zsh/site-functions"];
  };
  # My primary flake shell with all of it's packages
  wrapShell = shell:
    wrapPackage {
      inherit pkgs;
      package = shell;
      runtimeInputs = tools;
      env = {
        EDITOR = lib.getExe editor;
        MANPAGER = lib.getExe packages.bat-man-pager;
        MANROFFOPT = "-c";
        # New shells inherit this environment instead of an older profile.
        SHELL = "\${BASH_SOURCE[0]}";
      };
    };
}
