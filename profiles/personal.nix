{
  modules = ["environment" "nh-clean"];
  roles = {
    shell = "zsh";
    editor = "kakoune";
  };
  settings = {
    preferences.user.name = "ds2";
    system.stateVersion = "25.11";
  };
}
