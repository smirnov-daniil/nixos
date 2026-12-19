{
  autoDownload,
  addGoblinTrack,
  minSeeders,
  maxMovieGiB,
  maxEpisodeGiB,
}: {
  language = "ru";
  secondLanguage = "en";
  extraLanguages = "";
  scannerEnabled = true;
  recheckDays = 3;
  scanRadarr = true;
  scanSonarr = true;
  autoGrab =
    if autoDownload
    then "any"
    else "off";
  inherit minSeeders addGoblinTrack;
  autoMinSeeders = minSeeders;
  mergeMaxDonorGB = maxMovieGiB;
  maxEpisodeSizeGB = maxEpisodeGiB;
  autoWatchNew = "off";
  firstGrab = false;
  mergeOnly = true;
  mergeEnabled = true;
  mergePrimaryDefault = true;
  qualityUpgrades = false;
  retryOnStall = false;
  verifySpeech = false;
  qbitStopStalled = false;
  qbitRemoveImported = false;
  qbitCategory = "updaterr";
  forceImport = false;
  mergeDeleteDonor = true;
  stagingDirRadarr = "";
  stagingDirSonarr = "";
  updateCheck = false;
  useGpu = false;
}
