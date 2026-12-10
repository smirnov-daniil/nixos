{inputs, ...}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    inherit (pkgs) lib;
    rex = inputs.rex.packages.${system}.rex;
    sources = {
      x86_64-linux = {
        arch = "x86_64";
        hash = "sha256-UjcwflMzQGeW5CqPBC4K/2MJh1iA7IltpaMzIxcLL9M=";
      };
      aarch64-linux = {
        arch = "aarch64";
        hash = "sha256-PR/uzxmJv5fhXKAGEtj6r48n5nkjHh2rWXEHn5NBA94=";
      };
    };
    source = sources.${system};
    rex-tui = pkgs.stdenv.mkDerivation rec {
      pname = "rex-tui";
      version = "1.2.0";
      src = pkgs.fetchurl {
        url = "https://github.com/zzwong/rex-ox/releases/download/v${version}/rex-ox-${version}-linux-${source.arch}.tar.gz";
        inherit (source) hash;
      };
      nativeBuildInputs = [pkgs.autoPatchelfHook pkgs.makeWrapper];
      buildInputs = [pkgs.stdenv.cc.cc.lib];
      dontConfigure = true;
      dontBuild = true;
      installPhase = ''
        runHook preInstall
        install -Dm755 bin/rex-tui "$out/bin/rex-tui"
        mkdir -p "$out/share/doc" "$out/share/licenses"
        cp -r share/doc/rex-ox "$out/share/doc/"
        cp -r share/licenses/rex-ox "$out/share/licenses/"
        wrapProgram "$out/bin/rex-tui" \
          --prefix PATH : ${lib.makeBinPath [rex pkgs.openssh]}
        runHook postInstall
      '';
      meta = {
        description = "Unofficial terminal client for the Rex multiplexer";
        homepage = "https://github.com/zzwong/rex-ox";
        license = lib.licenses.mit;
        sourceProvenance = [lib.sourceTypes.binaryNativeCode];
        platforms = builtins.attrNames sources;
        mainProgram = "rex-tui";
      };
    };
  in {
    packages = {inherit rex rex-tui;};
    checks =
      lib.mapAttrs' (name: value: {
        name = "rex-${name}";
        inherit value;
      })
      inputs.rex.checks.${system}
      // {
        rex-session = pkgs.runCommand "rex-session-check" {nativeBuildInputs = [pkgs.python3];} ''
          python3 ${./test_session.py} ${lib.getExe rex} ${lib.getExe rex-tui} ${lib.getExe pkgs.bashInteractive}
          touch "$out"
        '';
        rex-tui = pkgs.runCommand "rex-tui-check" {} ''
          export HOME="$TMPDIR/home"
          mkdir -p "$HOME"
          ${lib.getExe rex-tui} --version
          ${lib.getExe rex-tui} --help >/dev/null
          touch "$out"
        '';
      };
  };
}
