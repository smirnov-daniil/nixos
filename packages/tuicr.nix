{inputs, ...}: {
  perSystem = {pkgs, ...}: {
    packages.tuicr = pkgs.rustPlatform.buildRustPackage {
      pname = "tuicr";
      version = (builtins.fromTOML (builtins.readFile "${inputs.tuicr}/Cargo.toml")).package.version;
      src = inputs.tuicr;
      cargoLock.lockFile = "${inputs.tuicr}/Cargo.lock";
      doCheck = false;
      meta.mainProgram = "tuicr";
    };
  };
}
