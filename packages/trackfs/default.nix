{
  perSystem = {pkgs, ...}: let
    rev = "23b186b9c4fadc2b5e5f08c03f4bcce9bddff2dc";
    python = pkgs.python3.withPackages (p: [p.lark p.mfusepy p.mutagen]);
    trackfs = pkgs.stdenvNoCC.mkDerivation {
      pname = "trackfs-jellyfin";
      version = "0.2.6";
      src = pkgs.fetchzip {
        name = rev;
        extension = "tar.gz";
        url = "https://codeload.github.com/andresch/trackfs/tar.gz/${rev}";
        hash = "sha256-UzH7Ewt1CN45ohXQfiajS2h1EHpiegqsxN7ysSwKN+c=";
      };
      nativeBuildInputs = [pkgs.makeWrapper];
      installPhase = ''
        mkdir -p "$out/share/trackfs"
        cp LICENSE.md trackfs/cuesheet.py "$out/share/trackfs/"
        cp ${./view.py} "$out/share/trackfs/view.py"
        cp ${./catalog.py} "$out/share/trackfs/catalog.py"
        makeWrapper ${python}/bin/python3 "$out/bin/trackfs-catalog" \
          --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.flac pkgs.ffmpeg-headless]} \
          --add-flags "-B $out/share/trackfs/catalog.py"
        makeWrapper ${python}/bin/python3 "$out/bin/trackfs" \
          --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.flac pkgs.ffmpeg-headless]} \
          --add-flags "-B $out/share/trackfs/view.py"
      '';
      meta = {
        homepage = "https://github.com/andresch/trackfs";
        license = pkgs.lib.licenses.lgpl3Plus;
        mainProgram = "trackfs";
        platforms = pkgs.lib.platforms.linux;
      };
    };
  in {
    packages.trackfs = trackfs;
    checks.trackfs = pkgs.runCommand "trackfs-test" {nativeBuildInputs = [python pkgs.flac pkgs.ffmpeg-headless];} ''
      PYTHONPATH=${trackfs}/share/trackfs python3 ${./test.py}
      touch "$out"
    '';
  };
}
