{...}: {
  perSystem = {pkgs, ...}: let
    python = pkgs.python3.withPackages (p: [p.websocket-client]);
    responseSchema = pkgs.writeText "sysq-response-schema.json" (builtins.readFile ./response-schema.json);
    skillPrompt = pkgs.writeText "sysq-shell-guide.md" (builtins.readFile ./skill/SKILL.md);
    zshIntegration = pkgs.writeText "sysq.zsh" (builtins.readFile ./sysq.zsh);
    codexClient = pkgs.writeText "sysq-codex-client.py" (builtins.readFile ./codex_client.py);

    sysq = pkgs.writeShellApplication {
      name = "sysq";
      runtimeInputs = with pkgs; [
        python
        coreutils
        findutils
        gawk
        gnugrep
        gum
        jq
        gnused
        sqlite
        wl-clipboard
        xclip
      ];
      text =
        builtins.replaceStrings
        ["@responseSchema@" "@skillPrompt@" "@zshIntegration@" "@codexClient@"]
        ["${responseSchema}" "${skillPrompt}" "${zshIntegration}" "${codexClient}"]
        (builtins.readFile ./sysq.sh);
    };
  in {
    packages.sysq = pkgs.symlinkJoin {
      name = "sysq";
      paths = [sysq];
      passthru = {inherit python;};
      postBuild = ''
        mkdir -p "$out/share/zsh/site-functions"
        cp ${./sysq.zsh} "$out/share/zsh/site-functions/sysq.zsh"
      '';
    };

    apps.sysq = {
      type = "app";
      meta.description = "Ask Codex about shell commands with optional local history context";
      program = "${sysq}/bin/sysq";
    };
  };
}
