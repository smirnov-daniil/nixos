{
  inputs,
  self,
  ...
}: {
  flake.nixosModules.nix = {
    imports = [self.modules.nixos.nix];
    features.nix.enable = true;
  };
  flake.modules.nixos.nix = {
    pkgs,
    lib,
    config,
    ...
  }: {
    imports = [
      inputs.nix-index-database.nixosModules.nix-index
    ];
    options.features.nix.enable = lib.mkEnableOption "local Nix tooling and cache policy";
    config = lib.mkMerge [
      {programs.nix-index-database.enable = lib.mkDefault config.features.nix.enable;}
      (lib.mkIf config.features.nix.enable {
        programs = {
          nix-index-database.comma.enable = lib.mkDefault true;
          nix-ld.enable = lib.mkDefault true;
        };
        nix.settings = {
          substituters = [
            "https://nix-community.cachix.org"
          ];
          trusted-public-keys = [
            "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          ];
          trusted-users = ["@wheel"];
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          max-jobs = lib.mkDefault "auto";
        };
        nix.optimise.automatic = lib.mkIf (!config.boot.isContainer) (lib.mkDefault true);
        nixpkgs.config.allowUnfree = true;
        environment.systemPackages = with pkgs; [
          # Nix tooling
          nil
          nixd
          statix
          alejandra
          manix
          nix-inspect
        ];
      })
    ];
  };
}
