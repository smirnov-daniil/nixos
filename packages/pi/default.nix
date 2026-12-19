{inputs, ...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: {
    packages.pi-unwrapped = inputs.pi.packages.${pkgs.stdenv.hostPlatform.system}.coding-agent;

    # Personal resources are a native local Pi package; the runtime only adds tools.
    packages.pi = inputs.wrappers.lib.wrapPackage {
      inherit pkgs;
      package = self'.packages.pi-unwrapped;
      runtimeInputs = [
        pkgs.clang-tools
        pkgs.eza
        pkgs.fd
        pkgs.gh
        pkgs.git
        pkgs.jujutsu
        pkgs.nodejs
        pkgs.ripgrep
        self'.packages.tuicr-agent-review
      ];
    };
  };
}
