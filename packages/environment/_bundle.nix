{
  pkgs,
  packages,
  wrapPackage,
  fullname,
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
  native = lib.remove packages.shell-completions tools;
  adapters = pkgs.runCommand "bundle-adapters" {} ''
    mkdir -p "$out/share/zsh"/{site-functions,vendor-completions}
    touch "$out/sources"
    for bin in ${lib.concatMapStringsSep " " (tool: "${lib.getBin tool}/bin") (native ++ [pkgs.sqlite pkgs.fzf-zsh-plugin])}; do
      for file in "$bin"/../share/zsh/{site-functions,vendor-completions}/_*; do
        if [[ -f "$file" ]]; then
          realpath "$file" >> "$out/sources"
        fi
      done
      for program in "$bin"/*; do
        if [[ -f "$program" && -x "$program" ]]; then
          echo "''${program##*/}"
        fi
      done
    done | sort -u > "$out/commands"
    for file in ${packages.shell-completions}/share/zsh/*/_*; do
      name="''${file##*/_}"
      if [[ $name == codex || $name == claude ]] || grep -Fxq "$name" "$out/commands"; then
        ln -s "$file" "$out/share/zsh/$(basename "$(dirname "$file")")/"
      fi
    done
  '';
in {
  inherit tools;
  completions = pkgs.buildEnv {
    name = "env-completions";
    paths = native ++ [(lib.lowPrio adapters)];
    pathsToLink = ["/share/zsh/site-functions" "/share/zsh/vendor-completions"];
    postBuild = ''
      cp ${adapters}/{commands,sources} "$out/"
      cd "$out/share/zsh/site-functions"
      for name in jj devenv openspec; do
        [[ -f "_$name" ]] || continue
        grep -Eq "^compdef [_a-zA-Z0-9]+ $name$" "_$name"
        sed -E -e "s|/nix/store/[^ ]+/bin/$name -- |$name -- |" \
          -e "s/^compdef ([_a-zA-Z0-9]+) $name$/\\1 \"\$@\"/" "_$name" > fixed
        mv -T fixed "_$name"
      done
      if [[ -f _nh ]]; then
        substitute _nh fixed --replace-fail 'compdef _caress_nh nh' '_caress_nh "$@"'
        mv -T fixed _nh
      fi
      if [[ -f _bw ]]; then
        cat _bw > fixed
        printf '\n_bw "$@"\n' >> fixed
        mv -T fixed _bw
      fi
    '';
  };
  # My primary flake shell with all of it's packages
  wrapShell = shell: editor:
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
