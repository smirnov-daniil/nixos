{
  description = "A very basic flake";

  inputs = {
    # Private sources: fetched by the invoking user's SSH agent, never at runtime.
    browsec-headless = {
      url = "git+ssh://git@github.com/smirnov-daniil/browsec-headless.git?ref=master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    skinem.url = "git+ssh://git@github.com/smirnov-daniil/tributum.git?ref=master";
    flake-parts.url = "github:hercules-ci/flake-parts";
    deploy-rs = {
      url = "github:serokell/deploy-rs";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl.url = "github:nix-community/NixOS-WSL/main";
    nix-minecraft = {
      url = "github:Infinidoge/nix-minecraft";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixflix = {
      url = "github:kiriwalawren/nixflix/d0752c864fc9920b707cce99a685221160e76a32";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wrapper-modules = {
      url = "github:BirdeeHub/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    wrappers = {
      url = "github:Lassulus/wrappers";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Package expressions must be available without import-from-derivation.
    herdr = {
      url = "github:herdrdev/herdr/cca4af8dfad160bc5fb5ae133b70882b5fe28f61";
      flake = false;
    };
    zen-browser = {
      url = "github:youwen5/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/stable/1.0.1.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pi = {
      url = "github:lukasl-dev/pi.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tuicr = {
      url = "github:agavra/tuicr/main";
      flake = false;
    };
    ccmux = {
      url = "github:epilande/ccmux/main";
      flake = false;
    };
    skillopt = {
      url = "github:microsoft/SkillOpt/8a4c96a23639eee6ce19de7579ac9006b6dd4a2a";
      flake = false;
    };

    nix-index-database = {
      url = "github:Mic92/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Runtime OpenGL/CUDA driver bridge for running Nix GUI apps on non-NixOS
    # (Ubuntu). Injects the host's installed NVIDIA libs at runtime, so it
    # works even when the host driver is newer than anything in nixpkgs.
    nix-gl-host = {
      url = "github:numtide/nix-gl-host";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: let
    inherit (import ./tools/_sources.nix) moduleFiles;

    outputs = inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      imports = [./parts.nix ./theme.nix] ++ moduleFiles ./.;
    };
  in
    outputs
    // {
      nixosModules = builtins.mapAttrs (_: module: module // {key = module._file;}) outputs.nixosModules;
    };
}
