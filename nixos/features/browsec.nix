{self, ...}: {
  # Opt-in host module: installs the app and gives browbox the capabilities it
  # needs to run unprivileged. The app is built with BROWSEC_PRIVILEGE_MODE=manual
  # so it spawns browbox directly; its sudo/pkexec provisioning cannot work here
  # (the sudoers self-check needs NOPASSWD and the browbox path on one line of
  # `sudo -n -l`, and a nix store path always wraps at sudo's 80-column no-tty
  # width), and no polkit agent runs under niri anyway.
  flake.nixosModules.browsec = {
    pkgs,
    config,
    lib,
    ...
  }: let
    cfg = config.programs.browsec;
    browsec = cfg.package;
  in {
    options.programs.browsec.users = lib.mkOption {
      type = lib.types.listOf lib.types.nonEmptyStr;
      default = [];
      description = "Local users permitted to run the Browsec GUI network helper.";
    };
    options.programs.browsec.package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.browsec;
    };

    config = lib.mkIf (cfg.users != []) {
      assertions = [
        {
          assertion = lib.all (name: config.users.users.${name}.isNormalUser or false) cfg.users;
          message = "programs.browsec.users must refer to declared desktop users.";
        }
      ];
      users.groups.browsec-browbox.members = lib.unique cfg.users;
      environment.systemPackages = [browsec];

      # File capabilities cannot live in the nix store, so this wrapper is what
      # actually carries them; the browbox inside the package is a shim that
      # execs it. cap_net_admin creates the TUN device and manages routes and
      # nftables; cap_net_raw covers the connectivity probes.
      security.wrappers.browsec-browbox = {
        source = "${browsec}/share/browsec/resources/xray/browbox-real";
        capabilities = "cap_net_admin,cap_net_raw+ep";
        owner = "root";
        group = "browsec-browbox";
        permissions = "u=rx,g=x,o=";
      };
    };
  };
}
