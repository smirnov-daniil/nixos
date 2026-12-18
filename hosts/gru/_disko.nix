{lib, ...}: {
  config.disko.rootMountPoint = "/mnt/disko-gru";
  config.fileSystems."/".options = lib.mkForce ["x-initrd.mount"];
  config.disko.devices.disk.system = {
    device = "/dev/disk/by-id/nvme-eui.0000000001000000e4d25c08cac55501";
    destroy = false;
    preCreateHook = ''
      echo "Refusing to repartition or format the existing Gru disk" >&2
      exit 1
    '';
    content = {
      type = "gpt";
      partitions = {
        esp = {
          priority = 1;
          start = "2048";
          size = "4352M";
          type = "EF00";
          label = "";
          uuid = "29de2149-b4af-4217-8a32-752c8f629ad3";
          device = "/dev/disk/by-uuid/F14B-6470";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = ["fmask=0022" "dmask=0022"];
          };
        };
        root = {
          _index = 3;
          start = "8914944";
          size = "972409M";
          label = "";
          uuid = "3833665f-7a34-4e44-8292-ac6ece44b6ec";
          device = "/dev/disk/by-uuid/9d94b5eb-e70c-4189-8bec-e23fe27364d2";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
            extraArgs = ["-L" "nixos"];
          };
        };
      };
    };
  };
}
