{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages) updaterr;
    testPolicy = autoDownload:
      pkgs.writeText "updaterr-test-policy.json" (builtins.toJSON (import ../../../packages/updaterr/_settings.nix {
        inherit autoDownload;
        addGoblinTrack = true;
        minSeeders = 4;
        maxMovieGiB = 18;
        maxEpisodeGiB = 6;
      }));
  in {
    checks.updaterr = pkgs.runCommand "updaterr-test" {nativeBuildInputs = [updaterr pkgs.python3 pkgs.nodejs pkgs.ffmpeg-headless pkgs.mkvtoolnix-cli];} ''
      ffmpeg -v error -f lavfi -i color=size=32x32:rate=1:duration=240 \
        -f lavfi -i anoisesrc=sample_rate=8000:duration=240:seed=23 \
        -c:v ffv1 -c:a flac -metadata:s:a:0 language=eng original.mkv
      ffmpeg -v error -i original.mkv -c copy -metadata:s:a:0 language=rus donor.mkv
      python3 ${./test.py} ${testPolicy true}
      python3 ${./test.py} ${testPolicy true} second
      python3 ${./test.py} ${testPolicy false} manual
      node ${./test-merge.js} ${updaterr}/share/updaterr/src
      touch "$out"
    '';
  };
}
