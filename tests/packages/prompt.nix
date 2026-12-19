{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: {
    checks.jj-prompt =
      pkgs.runCommand "jj-prompt" {
        nativeBuildInputs = [self'.packages.oh-my-posh self'.packages.jujutsu pkgs.git];
      } ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        jj git init project
        cd project
        before=$(jj --ignore-working-copy log -r @ --no-graph -T commit_id)
        change=$(jj --ignore-working-copy log -r @ --no-graph -T change_id)
        touch untracked
        oh-my-posh print primary --shell zsh | tee ../prompt
        grep -F "''${change:0:8}" ../prompt
        test "$(jj --ignore-working-copy log -r @ --no-graph -T commit_id)" = "$before"
        touch "$out"
      '';
  };
}
