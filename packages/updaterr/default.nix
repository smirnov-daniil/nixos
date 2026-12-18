{
  perSystem = {pkgs, ...}: let
    testPolicy = pkgs.writeText "updaterr-test-policy.json" (builtins.toJSON (import ./_settings.nix {
      autoDownload = true;
      minSeeders = 4;
      maxMovieGiB = 18;
      maxEpisodeGiB = 6;
    }));
    updaterr = pkgs.stdenvNoCC.mkDerivation {
      pname = "updaterr";
      version = "1.4.1";
      src = pkgs.fetchFromGitHub {
        owner = "nechodom";
        repo = "updaterr";
        rev = "3ee3dfcb5b2864d1618ac0ff7f6b487102873d4e";
        hash = "sha256-imp0F5kbgX2sYFaYjKGUtB1ts0srzKLh5NRf/hnceb0=";
      };

      patches = [./sidecar.patch];
      nativeBuildInputs = [pkgs.makeWrapper];
      installPhase = ''
        runHook preInstall
        mkdir -p "$out/share/updaterr"
        cp -r package.json src public public-classic "$out/share/updaterr/"
        cp ${./policy.js} "$out/share/updaterr/src/policy.js"
        cp ${./sidecar.js} "$out/share/updaterr/src/sidecar.js"
        makeWrapper ${pkgs.lib.getExe pkgs.nodejs} "$out/bin/updaterr" \
          --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.ffmpeg-headless pkgs.mkvtoolnix-cli]} \
          --add-flags "$out/share/updaterr/src/server.js"
        runHook postInstall
      '';

      meta = {
        homepage = "https://github.com/nechodom/updaterr";
        license = pkgs.lib.licenses.mit;
        mainProgram = "updaterr";
        platforms = pkgs.lib.platforms.linux;
      };
    };
  in {
    packages.updaterr = updaterr;
    checks.updaterr = pkgs.runCommand "updaterr-test" {nativeBuildInputs = [updaterr pkgs.python3 pkgs.nodejs pkgs.ffmpeg-headless pkgs.mkvtoolnix-cli];} ''
      ffmpeg -v error -f lavfi -i color=size=32x32:rate=1:duration=240 \
        -f lavfi -i anoisesrc=sample_rate=8000:duration=240:seed=23 \
        -c:v ffv1 -c:a flac -metadata:s:a:0 language=eng original.mkv
      ffmpeg -v error -i original.mkv -c copy -metadata:s:a:0 language=rus donor.mkv
      python3 ${./test.py} ${testPolicy}
      python3 ${./test.py} ${testPolicy} second
      node ${./test-merge.js} ${updaterr}/share/updaterr/src
      touch "$out"
    '';
  };
}
