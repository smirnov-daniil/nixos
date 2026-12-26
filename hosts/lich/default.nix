{
  platform = "nixos";
  profiles = ["system" "personal"];
  modules = ["wsl" "wsl-no-wifi"];
  local.wheel = true;
}
