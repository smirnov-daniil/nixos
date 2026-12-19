pkgs:
pkgs.python3.withPackages (ps: [
  ps.mutagen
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
])
