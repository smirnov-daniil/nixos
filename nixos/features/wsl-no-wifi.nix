{
  flake.nixosModules.wsl-no-wifi = {lib, ...}: {
    networking = {
      networkmanager.unmanaged = ["type:wifi"];
      wireless.enable = lib.mkForce false;
      wireless.iwd.enable = lib.mkForce false;
    };
  };
}
