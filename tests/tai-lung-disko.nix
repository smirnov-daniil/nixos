{self, ...}: {
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    node = self.nixosConfigurations.tai-lung;
    host = node.config;
    extended =
      (node.extendModules {
        modules = [
          {
            fileSystems."/".options = ["relatime"];
            fileSystems.${host.sanctum.media.mediaDir}.options = ["nosuid"];
          }
        ];
      }).config.fileSystems;
    disks = host.disko.devices.disk;
    fs = host.fileSystems;
    inherit (host.hardware) nvidia;
    inherit (nvidia) prime;
    subvolumes = ["backups" "bazarr" "jellyfin" "media" "prowlarr" "qbittorrent" "radarr" "sonarr"];
    checkSubvolume = name: let
      mount = fs.${disks.data.content.partitions.data.content.subvolumes.${name}.mountpoint};
    in
      mount.device
      == "/dev/disk/by-label/data"
      && mount.fsType == "btrfs"
      && lib.all (option: lib.elem option mount.options) ["subvol=${name}" "compress=zstd" "noatime"];
  in {
    checks.tai-lung-disko = assert host.disko.enableConfig;
    assert host.boot.loader.systemd-boot.enable && host.boot.loader.efi.canTouchEfiVariables;
    assert host.hardware.graphics.enable && host.services.xserver.videoDrivers == ["nvidia"];
    assert !nvidia.open && nvidia.nvidiaSettings && nvidia.package == host.boot.kernelPackages.nvidiaPackages.production;
    assert prime.offload.enable && prime.offload.enableOffloadCmd && !prime.sync.enable;
    assert prime.intelBusId == "PCI:0:2:0" && prime.nvidiaBusId == "PCI:1:0:0";
    assert disks.system.device == "/dev/disk/by-id/wwn-0x5001b448b8949574" && disks.data.device == "/dev/disk/by-id/wwn-0x50014ee65c2f498b";
    assert builtins.attrNames disks.data.content.partitions.data.content.subvolumes == subvolumes;
    assert host.disko.rootMountPoint == "/mnt/disko-tai-lung";
    assert builtins.attrNames disks == ["data" "system"];
    assert lib.all (disk: !disk.destroy && lib.hasInfix "exit 1" disk.preCreateHook) (lib.attrValues disks);
    assert lib.all (mount: !mount.autoFormat && !mount.autoResize) (lib.attrValues fs);
    assert fs."/".fsType == "ext4" && fs."/".device == "/dev/disk/by-uuid/c94a11e7-e1d3-4a08-b68f-e0e0a78bd8b1";
    assert lib.elem "x-initrd.mount" fs."/".options;
    assert lib.all (option: lib.elem option extended."/".options) ["x-initrd.mount" "relatime"];
    assert lib.all (option: lib.elem option extended.${host.sanctum.media.mediaDir}.options) ["nosuid" "subvol=media" "compress=zstd" "noatime"];
    assert lib.elem "subvol=backups" fs.${host.sanctum.media.backup.mountPoint}.options;
    assert fs."/boot".fsType == "vfat" && fs."/boot".device == "/dev/disk/by-uuid/12C7-C218";
    assert fs."/boot".options == ["fmask=0022" "dmask=0022"];
    assert map (swap: swap.device) host.swapDevices == ["/dev/disk/by-uuid/7c98292f-422d-476f-8600-e478f024eba5"];
    assert lib.all checkSubvolume subvolumes;
      pkgs.runCommand "tai-lung-disko" {} "touch $out";
  };
}
