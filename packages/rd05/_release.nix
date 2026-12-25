{
  pkgs,
  downloads,
}: let
  archives = builtins.filter (file: builtins.match "(usign|ucert|fwtool)-.*" file.name != null) downloads.archives;
  inputs = pkgs.linkFarm "rd05-release-archives" archives;
  tools =
    pkgs.runCommandCC "rd05-release-tools" {
      buildInputs = [pkgs.libubox pkgs.json_c];
    } ''
      mkdir -p "$out/bin"
      for name in usign ucert fwtool; do
        mkdir "$name"
        ${pkgs.zstd}/bin/zstd -dc < ${inputs}/"$name"-*.tar.zst | tar xf - --strip-components=1 -C "$name"
      done
      (cd usign && cc -O2 -std=gnu99 ed25519.c edsign.c f25519.c fprime.c sha512.c main.c base64.c -o "$out/bin/usign")
      (cd ucert && cc -O2 -std=gnu99 -DUCERT_FULL -DUCERT_HOST_BUILD ucert.c usign-exec.c -lubox -lblobmsg_json -ljson-c -o "$out/bin/ucert")
      (cd fwtool && cc -O2 -std=gnu99 fwtool.c -o "$out/bin/fwtool")
    '';
  package = pkgs.writeShellScriptBin "rd05-release" ''
    export PATH=${pkgs.lib.makeBinPath [tools pkgs.squashfsTools]}
    exec ${pkgs.python3}/bin/python3 -I ${./release.py} "$@"
  '';
in {
  inherit package;
  check =
    pkgs.runCommand "rd05-release-check" {
      nativeBuildInputs = [package tools pkgs.squashfsTools];
    } ''
      bash ${./test-release.sh}
      touch "$out"
    '';
}
