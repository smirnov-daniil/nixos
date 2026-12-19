{
  perSystem = {pkgs, ...}: let
    python = pkgs.python3.withPackages (ps: [
      ps.mutagen
      ps.fastbencode
      ps.requests
      (ps.buildPythonPackage {
        pname = "yandex-music";
        version = "3.2.3";
        format = "wheel";
        src = pkgs.fetchurl {
          url = "https://files.pythonhosted.org/packages/74/be/b25c5d5cf1431f1178388b92b830a3081b8cf18b7a4e0a3766ae110e1dc0/yandex_music-3.2.3-py3-none-any.whl";
          hash = "sha256-NxknUiGPurmFdZkM4rEI+Gr6jqP6M7sppg5+e0+OsvA=";
        };
        dependencies = [ps.requests ps.pysocks ps.typing-extensions];
        pythonImportsCheck = ["yandex_music"];
      })
      (ps.toPythonModule (pkgs.runCommand "sanctum-music-modules" {} ''
        dir="$out/${pkgs.python3.sitePackages}/sanctum_music"
        mkdir -p "$dir"
        cp ${./likes.py} "$dir/likes.py"
        cp ${./fetch.py} "$dir/fetch.py"
      ''))
    ]);
  in {
    packages.sanctum-music =
      pkgs.runCommand "sanctum-music" {
        nativeBuildInputs = [pkgs.makeWrapper];
        passthru = {inherit python;};
        meta = {
          description = "Yandex Music library matching and limited album and track imports";
          platforms = pkgs.lib.platforms.linux;
        };
      } ''
        makeWrapper ${python}/bin/python3 "$out/bin/sanctum-likes" --add-flags "-I -B -m sanctum_music.likes"
        makeWrapper ${python}/bin/python3 "$out/bin/sanctum-fetch" --add-flags "-I -B -m sanctum_music.fetch" \
          --prefix PATH : ${pkgs.lib.makeBinPath [pkgs.flac]}
      '';
  };
}
