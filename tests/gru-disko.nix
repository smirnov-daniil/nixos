{self, ...}: {
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    node = self.nixosConfigurations.gru;
    host = node.config;
    extended = (node.extendModules {modules = [{fileSystems."/".options = ["relatime"];}];}).config.fileSystems;
    disks = host.disko.devices.disk;
    disk = disks.system;
    partitions = disk.content.partitions;
    fs = host.fileSystems;
    limine = host.boot.loader.limine;
    inherit (host.hardware) nvidia;
    inherit (nvidia) prime;
  in {
    checks.gru-disko = assert host.disko.enableConfig && host.disko.rootMountPoint == "/mnt/disko-gru";
    assert builtins.attrNames disks == ["system"] && disk.device == "/dev/disk/by-id/nvme-eui.0000000001000000e4d25c08cac55501";
    assert !disk.destroy && lib.hasInfix "exit 1" disk.preCreateHook;
    assert disk.content.type == "gpt" && builtins.attrNames partitions == ["esp" "root"];
    assert partitions.esp._index == 1 && partitions.root._index == 3;
    assert lib.all (mount: !mount.autoFormat && !mount.autoResize) (lib.attrValues fs);
    assert fs."/".fsType == "ext4" && fs."/".device == "/dev/disk/by-uuid/9d94b5eb-e70c-4189-8bec-e23fe27364d2";
    assert lib.elem "x-initrd.mount" fs."/".options;
    assert lib.all (option: lib.elem option extended."/".options) ["x-initrd.mount" "relatime"];
    assert fs."/boot".fsType == "vfat" && fs."/boot".device == "/dev/disk/by-uuid/F14B-6470";
    assert fs."/boot".options == ["fmask=0022" "dmask=0022"];
    assert map (swap: {inherit (swap) device size;}) host.swapDevices
    == [
      {
        device = "/swapfile";
        size = 8192;
      }
    ];
    assert host.zramSwap.enable == ((import ../hosts/gru).zramSwap.enable or false);
    assert host.boot.loader.efi.canTouchEfiVariables;
    assert !limine.enableEditor && !limine.efiInstallAsRemovable && limine.maxGenerations == 10;
    assert host.boot.kernelPackages.kernel == node.pkgs.linuxPackages_latest.kernel;
    assert host.services.xserver.videoDrivers == ["modesetting" "nvidia"];
    assert host.hardware.graphics.enable && !nvidia.open && nvidia.package == host.boot.kernelPackages.nvidiaPackages.production;
    assert nvidia.modesetting.enable && nvidia.powerManagement.enable && nvidia.powerManagement.finegrained && nvidia.dynamicBoost.enable;
    assert prime.intelBusId == (import ../hosts/gru/_intel.nix lib).busId && prime.nvidiaBusId != prime.intelBusId && prime.nvidiaBusId != "";
    assert prime.offload.enable && prime.offload.enableOffloadCmd && !prime.sync.enable;
    assert limine.enable && limine.efiSupport && !limine.biosSupport;
      pkgs.runCommand "gru-disko" {} "touch $out";
  };
}
