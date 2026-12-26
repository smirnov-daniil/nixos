{inputs, ...}: {
  flake.nixosModules.gru-hardware = {
    config,
    lib,
    modulesPath,
    pkgs,
    ...
  }: {
    imports = [
      (modulesPath + "/installer/scan/not-detected.nix")
      inputs.disko.nixosModules.disko
      ./_disko.nix
    ];

    services.xserver.videoDrivers = ["modesetting" "nvidia"];
    hardware.graphics.enable = true;

    hardware.nvidia = {
      open = false;
      package = config.boot.kernelPackages.nvidiaPackages.production;
      modesetting.enable = true;

      powerManagement = {
        enable = true;
        finegrained = true;
      };
      dynamicBoost.enable = true;
      nvidiaSettings = true;

      prime = {
        offload = {
          enable = true;
          enableOffloadCmd = true;
        };
        sync.enable = lib.mkDefault false;
        intelBusId = "PCI:0:2:0";
        nvidiaBusId = "PCI:1:0:0";
      };
    };

    boot = {
      kernelPackages = pkgs.linuxPackages_latest;

      loader = {
        limine = {
          enable = true;
          efiSupport = true;
          biosSupport = false;
          efiInstallAsRemovable = false;
          enableEditor = false;
          maxGenerations = 10;
        };
        efi.canTouchEfiVariables = true; # let NixOS add a boot entry
      };

      supportedFilesystems.ntfs = true;
      initrd.availableKernelModules = [
        "xhci_pci"
        "thunderbolt"
        "vmd"
        "nvme"
      ];
      initrd.kernelModules = [];
      kernelModules = ["kvm-intel"];
      extraModulePackages = [];
    };

    swapDevices = [
      # {device = "/dev/disk/by-uuid/87c7641f-ef30-4186-9859-f28abdc1dcc8";}
      {
        device = "/swapfile";
        size = 8192;
      }
    ];

    # Enables DHCP on each ethernet and wireless interface. In case of scripted networking
    # (the default) this is the recommended approach. When using systemd-networkd it's
    # still possible to use this option, but it's recommended to use it in conjunction
    # with explicit per-interface declarations with `networking.interfaces.<interface>.useDHCP`.
    networking.useDHCP = lib.mkDefault true;
    # networking.interfaces.eno2.useDHCP = lib.mkDefault true;
    # networking.interfaces.wlo1.useDHCP = lib.mkDefault true;

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
    hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  };
}
