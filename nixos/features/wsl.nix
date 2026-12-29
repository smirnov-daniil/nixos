{
  inputs,
  self,
  ...
}: {
  flake.modules.nixos.wsl = {
    lib,
    config,
    ...
  }: let
    user = config.users.users.${config.wsl.defaultUser};
    gid = config.users.groups.${user.group}.gid;
  in {
    imports = [
      self.modules.nixos.access
      inputs.nixos-wsl.nixosModules.default
    ];
    config.wsl = lib.mkIf config.wsl.enable {
      interop.register = lib.mkDefault true;
      docker-desktop.enable = lib.mkDefault true;
      defaultUser = lib.mkDefault config.features.user-account.name;
      startMenuLaunchers = lib.mkDefault true;
      wslConf = {
        automount.options = lib.mkDefault (
          assert lib.assertMsg (user.uid != null && gid != null) "Set a numeric uid and primary gid for the WSL user or specify wsl.wslConf.automount.options."; "metadata,uid=${toString user.uid},gid=${toString gid}"
        );
        # wsl2 = {
        #   networkingMode = "mirrored";
        #   processors = 10;
        #   autoProxy = true;
        #   dnsTunneling = true;
        #   localhostForwarding = true;
        # };
        # experimental = {
        #   autoMemoryReclaim = "gradual";
        #   firewall = true;
        #   bestEffortDnsParsing = true;
        # };
        network.generateResolvConf = lib.mkDefault (config.networking.nameservers == [] && !config.services.resolved.enable);
      };
    };
    config.assertions = [
      {
        assertion = !config.wsl.enable || (config.access.wheel && config.wsl.defaultUser == config.features.user-account.name);
        message = "WSL grants wheel to its default user; set access.wheel for that primary user.";
      }
    ];
  };
}
