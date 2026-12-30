{pkgs}: let
  lines = pkgs.lib.splitString "\n" (pkgs.lib.removeSuffix "\n" (builtins.readFile ./requests.list));
  archive = line: let
    pair = builtins.match "([A-Za-z0-9][A-Za-z0-9_.+~-]+) ([a-f0-9]{64})" line;
    file = builtins.elemAt pair 0;
    sha256 = builtins.elemAt pair 1;
    name = builtins.replaceStrings ["~"] ["-"] file;
    path = pkgs.fetchurl {
      inherit name sha256;
      urls =
        pkgs.lib.optional (file == "linux-6.6.114.tar.xz") "https://cdn.kernel.org/pub/linux/kernel/v6.x/${file}"
        ++ [
          "https://sources.openwrt.org/${file}"
          "https://sources.cdn.openwrt.org/${file}"
          "https://downloads.openwrt.org/sources/${file}"
        ];
    };
  in {
    name = file;
    inherit path;
  };
  files = map archive lines;
in
  assert builtins.length files == 115;
  assert builtins.length (pkgs.lib.unique (map (f: f.name) files)) == builtins.length files;
    pkgs.linkFarm "rd05-downloads" files // {archives = files;}
