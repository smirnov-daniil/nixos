{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages) trackfs;
    inherit (trackfs) python;
  in {
    checks.trackfs = pkgs.runCommand "trackfs-test" {nativeBuildInputs = [python pkgs.flac pkgs.ffmpeg-headless];} ''
      PYTHONPATH=${trackfs}/share/trackfs python3 ${./test.py}
      touch "$out"
    '';
  };
}
