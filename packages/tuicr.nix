{inputs, ...}: {
  perSystem = {pkgs, ...}: {
    packages.tuicr = pkgs.rustPlatform.buildRustPackage {
      pname = "tuicr";
      version = (builtins.fromTOML (builtins.readFile "${inputs.tuicr}/Cargo.toml")).package.version;
      src = inputs.tuicr;
      cargoLock.lockFile = "${inputs.tuicr}/Cargo.lock";
      nativeBuildInputs = [pkgs.pkg-config];
      buildInputs = [pkgs.libgit2 pkgs.oniguruma];
      doCheck = false;
      meta.mainProgram = "tuicr";
    };
  };
}
