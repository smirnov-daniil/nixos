{lib, ...}: let
  existingDisk = device: partitions: {
    inherit device;
    destroy = false;
    preCreateHook = ''
      echo "Refusing to repartition or format an existing Tai Lung disk" >&2
      exit 1
    '';
    content = {
      type = "gpt";
      inherit partitions;
    };
  };
  names = ["backups" "bazarr" "jellyfin" "media" "prowlarr" "qbittorrent" "radarr" "sonarr"];
  subvolumes = lib.genAttrs names (name: {
    mountpoint = "/srv/${name}";
    mountOptions = ["compress=zstd" "noatime"];
  });
in {
  config.fileSystems =
    {
      "/".options = lib.mkForce ["x-initrd.mount"];
    }
    // lib.mapAttrs' (name: volume:
      lib.nameValuePair volume.mountpoint {
        options = lib.mkForce (["subvol=${name}"] ++ volume.mountOptions);
      })
    subvolumes;
  config.disko.rootMountPoint = "/mnt/disko-tai-lung";
  config.disko.devices.disk = {
    system = existingDisk "/dev/disk/by-id/wwn-0x5001b448b8949574" {
      esp = {
        priority = 1;
        size = "512M";
        type = "EF00";
        label = "";
        uuid = "1eec492a-a98f-4b1f-a06c-32c937ae940d";
        device = "/dev/disk/by-uuid/12C7-C218";
        content = {
          type = "filesystem";
          format = "vfat";
          mountpoint = "/boot";
          mountOptions = ["fmask=0022" "dmask=0022"];
        };
      };
      root = {
        priority = 2;
        size = "224359M";
        label = "";
        uuid = "ca21f3c2-4709-45f2-805e-68024a76f728";
        device = "/dev/disk/by-uuid/c94a11e7-e1d3-4a08-b68f-e0e0a78bd8b1";
        content = {
          type = "filesystem";
          format = "ext4";
          mountpoint = "/";
        };
      };
      swap = {
        priority = 3;
        size = "4071M";
        label = "";
        uuid = "7359d382-83a9-44de-88f0-c929838020f5";
        device = "/dev/disk/by-uuid/7c98292f-422d-476f-8600-e478f024eba5";
        content.type = "swap";
      };
    };
    data = existingDisk "/dev/disk/by-id/wwn-0x50014ee65c2f498b" {
      data = {
        size = "953868M";
        label = "";
        uuid = "f9198f92-f31b-4ebb-8fc9-49c02fdebaa1";
        device = "/dev/disk/by-label/data";
        content = {
          type = "btrfs";
          inherit subvolumes;
        };
      };
    };
  };
}
