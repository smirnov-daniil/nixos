{self, ...}: {
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    host = self.nixosConfigurations.gru.config;
    disks = host.disko.devices.disk;
    disk = disks.system;
    partitions = disk.content.partitions;
    fs = host.fileSystems;
    limine = host.boot.loader.limine;
  in {
    checks.gru-disko = assert host.disko.enableConfig && host.disko.rootMountPoint == "/mnt/disko-gru";
    assert builtins.attrNames disks == ["system"] && disk.device == "/dev/disk/by-id/nvme-eui.0000000001000000e4d25c08cac55501";
    assert !disk.destroy && lib.hasInfix "exit 1" disk.preCreateHook;
    assert disk.content.type == "gpt" && builtins.attrNames partitions == ["esp" "root"];
    assert partitions.esp._index == 1 && partitions.root._index == 3;
    assert lib.all (mount: !mount.autoFormat && !mount.autoResize) (lib.attrValues fs);
    assert fs."/".fsType == "ext4" && fs."/".device == "/dev/disk/by-uuid/9d94b5eb-e70c-4189-8bec-e23fe27364d2";
    assert fs."/".options == ["x-initrd.mount"];
    assert fs."/boot".fsType == "vfat" && fs."/boot".device == "/dev/disk/by-uuid/F14B-6470";
    assert fs."/boot".options == ["fmask=0022" "dmask=0022"];
    assert map (swap: {inherit (swap) device size;}) host.swapDevices
    == [
      {
        device = "/swapfile";
        size = 8192;
      }
    ];
    assert host.zramSwap.enable;
    assert limine.enable && limine.efiSupport && !limine.biosSupport;
      pkgs.runCommand "gru-disko" {} "touch $out";
  };
}
