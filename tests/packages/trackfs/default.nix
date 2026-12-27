{
  self,
  inputs,
  ...
}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages) trackfs;
    inherit (trackfs) python;
  in {
    checks.trackfs-vm = import ./_vm.nix {
      inherit pkgs trackfs self;
      inherit (inputs.nixpkgs.lib) nixosSystem;
      fixture = self'.checks.trackfs;
    };
    checks.trackfs = pkgs.runCommand "trackfs-test" {nativeBuildInputs = [python pkgs.flac pkgs.ffmpeg-headless];} ''
      PYTHONPATH=${trackfs}/share/trackfs python3 ${./test.py}
      mkdir "$out"
      cp -r downloads/wavpack music/moved "$out/"
      cp catalogs/album.disabled "$out/album.json"
    '';
  };
}
