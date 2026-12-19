{
  flake.nixosModules.lich-hardware = {lib, ...}: let
    data = "/mnt/z";
  in {
    boot = {
      initrd.availableKernelModules = [];
      initrd.kernelModules = [];
      kernelModules = ["kvm-amd"];
      extraModulePackages = [];
    };

    fileSystems = {
      # "/lib/modules/6.6.87.2-microsoft-standard-WSL2" = {
      #   device = "none";
      #   fsType = "overlay";
      # };

      # Change 1000 to your user's specific UID
      # Change 100 to your user's primary GID (usually 'users' or 'wheel')

      "/" = {
        device = "/dev/disk/by-uuid/e744ca5c-2d3c-4290-a361-4056c7ddc96c";
        fsType = "ext4";
      };

      ${data} = {
        device = "/dev/disk/by-uuid/2602ef6c-b358-4ad1-9614-a3b3bb75ee58";
        fsType = "ext4";
      };

      "/workspace" = {
        device = "${data}/workspace";
        depends = [data];
        fsType = "none";
        options = ["bind"];
      };
    };

    swapDevices = [
      {device = "/dev/disk/by-uuid/51d7fee0-114e-4695-9521-eae1f44f73af";}
    ];

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  };
}
