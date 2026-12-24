{pkgs}: let
  cli = pkgs.bitwarden-cli;
  server = "https://vault.ssmirnovd.online";
in
  pkgs.writeShellApplication {
    name = "bw";
    text = ''
      if [[ -z ''${BITWARDENCLI_APPDATA_DIR:-} ]]; then
        export BITWARDENCLI_APPDATA_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/bitwarden-tai-lung"
        if [[ ! -d $BITWARDENCLI_APPDATA_DIR ]]; then
          ${pkgs.coreutils}/bin/mkdir -p -- "''${BITWARDENCLI_APPDATA_DIR%/*}"
          tmp=$(${pkgs.coreutils}/bin/mktemp -d "$BITWARDENCLI_APPDATA_DIR.XXXXXXXX")
          BITWARDENCLI_APPDATA_DIR="$tmp" ${cli}/bin/bw config server ${server} >/dev/null
          ${pkgs.coreutils}/bin/mv -T -- "$tmp" "$BITWARDENCLI_APPDATA_DIR"
        fi
      fi
      exec ${cli}/bin/bw "$@"
    '';
    derivationArgs.postCheck = ''
      ln -s ${cli}/share "$out/share"
      test -s "$out/share/zsh/site-functions/_bw"
      export HOME="$TMPDIR/home"
      "$target" status | ${pkgs.jq}/bin/jq -e '.serverUrl == "${server}" and .status == "unauthenticated"'
      "$target" config server https://example.invalid
      "$target" status | ${pkgs.jq}/bin/jq -e '.serverUrl == "https://example.invalid"'
      BITWARDENCLI_APPDATA_DIR="$TMPDIR/other" "$target" status | ${pkgs.jq}/bin/jq -e '.serverUrl != "${server}"'
    '';
  }
