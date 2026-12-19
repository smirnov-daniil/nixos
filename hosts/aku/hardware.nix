{
  flake.nixosModules.aku-hardware = {lib, ...}: {
    boot = {
      initrd.availableKernelModules = ["virtio_pci"];
      initrd.kernelModules = [];
      kernelModules = ["kvm-amd"];
      extraModulePackages = [];
    };

    fileSystems = {
      # "/lib/modules/6.6.114.1-microsoft-standard-WSL2" = {
      #   device = "none";
      #   fsType = "overlay";
      # };

      # Change 1000 to your user's specific UID
      # Change 100 to your user's primary GID (usually 'users' or 'wheel')

      "/" = {
        device = "/dev/disk/by-uuid/bafbf1b6-0b43-4f06-ab9f-1a0aaafe9cb1";
        fsType = "ext4";
      };
    };

    swapDevices = [
      {device = "/dev/disk/by-uuid/78ee9002-9743-4fc8-bcab-f42490941120";}
    ];

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  };
}
