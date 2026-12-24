{pkgs}: let
  pins = builtins.fromJSON (builtins.readFile ./noble.json);
  deb = path: sha256: {
    name = builtins.baseNameOf path;
    path = pkgs.fetchurl {
      name = builtins.replaceStrings ["~"] ["-"] (builtins.baseNameOf path);
      inherit sha256;
      urls = map (mirror: "https://${mirror}/ubuntu/${path}") ["archive.ubuntu.com" "mirrors.edge.kernel.org" "de.archive.ubuntu.com"];
    };
  };
  archives = pkgs.lib.mapAttrsToList deb pins;
  debs = pkgs.linkFarm "rd05-noble-archives" archives;
in
  assert builtins.length archives == 219;
  assert builtins.length (pkgs.lib.unique (map (archive: archive.name) archives)) == 219;
    pkgs.runCommand "rd05-build-env" {passthru = {inherit debs;};} ''
      set -eo pipefail
      mkdir "$out"
      for deb in ${debs}/*.deb; do
        ${pkgs.dpkg}/bin/dpkg-deb --fsys-tarfile "$deb" | tar --no-same-owner --no-same-permissions -xf - -C "$out"
      done
      cd "$out"
      mkdir -p tmp dev proc work dl etc home/build run source usr/local/bin
      for dir in bin sbin lib lib64; do
        if [[ ! -e $dir && ! -L $dir ]]; then ln -s "usr/$dir" "$dir"; fi
      done
      for pair in sh:bash cc:gcc c++:g++ awk:gawk yacc:bison.yacc which:which.debianutils lex:flex python:python3; do
        name=''${pair%:*}
        if [[ ! -e usr/bin/$name ]]; then ln -sfn "''${pair#*:}" "usr/bin/$name"; fi
      done
      printf 'root:x:0:0:root:/root:/bin/bash\nbuild:x:1000:100:Build:/home/build:/bin/bash\n' > etc/passwd
      printf 'root:x:0:\nbuild:x:100:\n' > etc/group
      printf '127.0.0.1 localhost rd05\n' > etc/hosts
      printf 'hosts: files\npasswd: files\ngroup: files\n' > etc/nsswitch.conf
      ${pkgs.bubblewrap}/bin/bwrap --unshare-all --die-with-parent --clearenv --uid 1000 --gid 100 \
        --setenv PATH /usr/bin:/bin --ro-bind "$out" / --proc /proc --dev /dev --tmpfs /tmp \
        --chdir /tmp /bin/bash -e <<'TEST'
      test "$(id -un)" = build
      test ! -e /nix/store
      for tool in which awk make patch cc g++ flex bison git xargs tar python3 perl; do command -v "$tool"; done
      printf 'int main(void) {return 0;}\n' | gcc -x c - -o test
      ./test
      TEST
    ''
