{
  profiles.system.enable = true;
  custom-hardware.intelgpu.enable = true;
  services.tailscale.enable = true;
  sanctum.media = {
    prowlarr.indexers = {
      noname = ["NoNaMe Club" "NoNaMe ClubL" "NNM-Club"];
      rutracker = ["RuTracker" "RuTracker.org"];
    };
    prowlarr.flareSolverrIndexers = ["noname" "rutracker"];
    musicFetch.albumIndexers = ["noname" "rutracker"];
  };
  system.stateVersion = "25.05";
}
