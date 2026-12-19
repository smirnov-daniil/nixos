{self, ...}: {
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    host = self.nixosConfigurations.tai-lung.config;
    disks = host.disko.devices.disk;
    fs = host.fileSystems;
    subvolumes = ["backups" "bazarr" "jellyfin" "media" "prowlarr" "qbittorrent" "radarr" "sonarr"];
    checkSubvolume = name: let
      mount = fs."/srv/${name}";
    in
      mount.device
      == "/dev/disk/by-label/data"
      && mount.fsType == "btrfs"
      && mount.options == ["subvol=${name}" "compress=zstd" "noatime"];
  in {
    checks.tai-lung-disko = assert host.disko.enableConfig;
    assert host.disko.rootMountPoint == "/mnt/disko-tai-lung";
    assert builtins.attrNames disks == ["data" "system"];
    assert lib.all (disk: !disk.destroy && lib.hasInfix "exit 1" disk.preCreateHook) (lib.attrValues disks);
    assert lib.all (mount: !mount.autoFormat && !mount.autoResize) (lib.attrValues fs);
    assert fs."/".fsType == "ext4" && fs."/".device == "/dev/disk/by-uuid/c94a11e7-e1d3-4a08-b68f-e0e0a78bd8b1";
    assert fs."/".options == ["x-initrd.mount"];
    assert fs."/boot".fsType == "vfat" && fs."/boot".device == "/dev/disk/by-uuid/12C7-C218";
    assert fs."/boot".options == ["fmask=0022" "dmask=0022"];
    assert map (swap: swap.device) host.swapDevices == ["/dev/disk/by-uuid/7c98292f-422d-476f-8600-e478f024eba5"];
    assert lib.all checkSubvolume subvolumes;
      pkgs.runCommand "tai-lung-disko" {} "touch $out";
  };
}
