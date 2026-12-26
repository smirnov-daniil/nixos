{
  platform = "nixos";
  profiles = ["system" "personal"];
  modules = ["wsl" "vm" "deploy-rs-initiator"];
  local = {
    wheel = true;
    incusAdmin = true;
  };
  settings.features.deploy-rs.initiator.enable = true;
}
