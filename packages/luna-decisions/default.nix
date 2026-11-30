{...}: {
  perSystem = {pkgs, ...}: let
    python = pkgs.python3.withPackages (p: [p.mcp p.httpx p.pydantic p.tomlkit]);
    package = pkgs.stdenvNoCC.mkDerivation {
      pname = "luna-decisions-mcp";
      version = "1";
      src = ./.;
      nativeBuildInputs = [pkgs.makeWrapper];
      installPhase = ''
        mkdir -p "$out/lib/luna-decisions"
        cp server.py setup.py "$out/lib/luna-decisions/"
        makeWrapper ${python}/bin/python3 "$out/bin/luna-decisions-mcp" \
          --add-flags "$out/lib/luna-decisions/server.py"
        makeWrapper ${python}/bin/python3 "$out/bin/luna-decisions-setup" \
          --add-flags "$out/lib/luna-decisions/setup.py"
      '';
      meta.mainProgram = "luna-decisions-mcp";
    };
  in {
    packages.luna-decisions-mcp = package;
    checks.luna-decisions-mcp =
      pkgs.runCommand "luna-decisions-mcp-tests" {
        nativeBuildInputs = [python];
      } ''
        cp -r ${./.} source
        chmod -R u+w source
        cd source
        python3 -B -m unittest discover -v
        touch "$out"
      '';
  };
}
