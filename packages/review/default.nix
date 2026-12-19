{lib, ...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    python = pkgs.python3.withPackages (p: [p.pyyaml]);
    review = pkgs.stdenvNoCC.mkDerivation {
      pname = "tuicr-agent-review";
      version = "1";
      src = ./.;
      passthru = {inherit python;};
      nativeBuildInputs = [pkgs.makeWrapper];
      installPhase = ''
        mkdir -p "$out/lib/review" "$out/share/agent-skills"
        cp reviewctl.py setup.py "$out/lib/review/"
        cp -r tuicr-review "$out/share/agent-skills/"
        makeWrapper ${python}/bin/python3 "$out/bin/reviewctl" \
          --add-flags "$out/lib/review/reviewctl.py" \
          --prefix PATH : ${lib.makeBinPath [self'.packages.tuicr self'.packages.jujutsu pkgs.git pkgs.fzf]}
        makeWrapper ${python}/bin/python3 "$out/bin/reviewctl-setup" \
          --add-flags "$out/lib/review/setup.py" \
          --add-flags "$out/share/agent-skills/tuicr-review"
      '';
      meta.mainProgram = "reviewctl";
    };
  in {
    packages.tuicr-agent-review = review;
  };
}
