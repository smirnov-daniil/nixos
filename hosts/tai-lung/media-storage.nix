{volumes}: {
  services.btrfs.autoScrub.fileSystems = [volumes.media];
  sanctum.media = {
    mediaDir = volumes.media;
    backup.mountPoint = volumes.backups;
  };
}
