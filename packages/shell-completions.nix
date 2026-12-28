{lib, ...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    generated = name: command: {
      name = "share/zsh/vendor-completions/_${name}";
      path = pkgs.runCommand "_${name}" {} ''
        export HOME="$TMPDIR"
        ${command} > "$out"
        grep -q '^#compdef' "$out"
        ${lib.optionalString (name == "secretspec") ''
          substituteInPlace "$out" --replace-fail 'compdef _clap_dynamic_completer_secretspec secretspec' '_clap_dynamic_completer_secretspec "$@"'
        ''}
      '';
    };
  in {
    packages.shell-completions = pkgs.linkFarm "shell-completions" (
      [
        (generated "rex" "${self'.packages.rex}/bin/rex completion zsh")
        (generated "secretspec" "${pkgs.devenv}/bin/secretspec completions zsh")
      ]
      ++ map (name: {
        name = "share/zsh/site-functions/_${name}";
        path = pkgs.writeText "_${name}" ''
          #compdef ${name}
          _arguments '--help' '--version' '*:file:_files'
        '';
      }) ["btop" "impala" "nil" "nixd" "nix-inspect" "serie" "wiremix"]
      ++ lib.mapAttrsToList (name: text: {
        name = "share/zsh/site-functions/${name}";
        path = pkgs.writeText name text;
      }) {
        _pi = ''
          #compdef pi
          _arguments '--version' '--help' '--provider=' '--model=' '--mode=[output mode]:mode:(text json rpc)' \
            '--print' '--continue' '--resume' '--session=' '--thinking=' \
            '1:command:(install remove uninstall update list config auth mcp)' '*:file:_files'
        '';
        _rex-tui = ''
          #compdef rex-tui
          _arguments '--version' '--help' '-S:server:' '1:command:(attach create ls probe)' '--json'
        '';
        _reviewctl = ''
          #compdef reviewctl
          _arguments '-h' '1:command:(open view context comments list add ack)' '*:file:_files'
        '';
        _tuicr = ''
          #compdef tuicr
          _arguments '--help' '--version' '--file=:file:_files' '--theme=' '--appearance=' \
            '1:command:(tui pr mr review update)' '*:file:_files'
        '';
        _statix = ''
          #compdef statix
          _arguments '--help' '1:command:(check fix single explain dump list help)' '*:file:_files'
        '';
        _cliphist = ''
          #compdef cliphist
          _arguments '1:command:(store list decode delete delete-query wipe version)'
        '';
        _oh-my-posh = ''
          #compdef oh-my-posh
          _arguments '--help' '1:command:(antigravity auth cache claude config copilot debug disable enable font get help init notice print shell stream toggle upgrade version)' '*:file:_files'
        '';
        _jjui = ''
          #compdef jjui
          _arguments '-config' '-help' '-install-lua-types' '-limit:number:' '-period:number:' '-revset:revset:' '-version' '*:directory:_directories'
        '';
        _alejandra = ''
          #compdef alejandra
          _arguments '--check' '--quiet' '--help' '--version' '--exclude=:path:_files' '--threads=:threads:' '*:file:_files'
        '';
        _fzf = ''
          #compdef fzf
          _arguments '--version' '--help' '--multi' '--exact' '--reverse' '--preview=' '--query=' '--filter=' '--height='
        '';
        _batwatch = ''
          #compdef batwatch
          _arguments '--file' '--watcher:watcher:(entr poll)' '--clear' '--no-clear' '*:file:_files'
        '';
        _batgrep = ''
          #compdef batgrep
          _arguments '--help' '--version' '--context=' '--ignore-case' '--fixed-strings' '*:file:_files'
        '';

        _codex = ''
          #compdef codex
          local completion
          completion=$(codex completion zsh) || return
          eval "$completion" || return
          _codex "$@"
        '';
        _claude = ''
          #compdef claude
          # Read only help, including nested commands recognized by the CLI.
          local help_text word
          local -a invocation subcommands options
          invocation=(claude)
          local -i index=2
          while true; do
            help_text=$(command "''${invocation[@]}" --help 2>/dev/null) || return
            subcommands=("''${(@f)$(printf '%s\n' "$help_text" | awk '
              /^Commands:/ { commands = 1; next }
              commands && /^  [[:alnum:]]/ {
                count = split($1, names, "|")
                for (i = 1; i <= count; i++) print names[i]
              }
            ')}")
            (( index < CURRENT )) || break
            word=$words[index]
            (( ''${subcommands[(Ie)$word]} )) || break
            invocation+=("$word")
            (( index++ ))
          done
          if [[ $PREFIX = -* ]]; then
            options=("''${(@f)$(printf '%s\n' "$help_text" | awk '
              /^  *-/ {
                for (i = 1; i <= NF && $i ~ /^-/; i++) {
                  gsub(/,/, "", $i)
                  print $i
                }
              }
            ')}")
            _describe 'option' options
          else
            if (( index == CURRENT )); then
              _describe 'command' subcommands
            fi
            _files
          fi
        '';
      }
    );
  };
}
