{inputs, ...}: {
  imports = [
    inputs.wrapper-modules.flakeModules.wrappers
    inputs.flake-parts.flakeModules.modules
    ./openwrt/hosts/slade
  ];

  options = {
    flake = inputs.flake-parts.lib.mkSubmoduleOptions {
      openwrtModules = inputs.nixpkgs.lib.mkOption {default = {};};
      openwrtConfigurations = inputs.nixpkgs.lib.mkOption {default = {};};
      wrappersModules = inputs.nixpkgs.lib.mkOption {
        default = {};
      };
    };
  };

  config = {
    systems = [
      # "aarch64-darwin"
      # "aarch64-linux"
      # "x86_64-darwin"
      "x86_64-linux"
    ];

    perSystem = {pkgs, ...}: {
      formatter = pkgs.alejandra;
    };
  };
}
