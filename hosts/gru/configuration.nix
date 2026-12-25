{
  self,
  inputs,
  ...
}: {
  flake.nixosModules.gru-configuration = {
    pkgs,
    config,
    lib,
    ...
  }: let
    secrets = (import ../_secrets.nix).gru;
  in {
    imports = [
      self.nixosModules.base
      self.nixosModules.general
      self.nixosModules.intel
      self.nixosModules.desktop
      self.nixosModules.display-mirror
      self.nixosModules.apps
      self.nixosModules.solaar
      inputs.browsec-headless.nixosModules.desktop
      self.nixosModules.wireguard
      self.nixosModules.deploy-rs-initiator
      inputs.sops-nix.nixosModules.default
    ];
    system.stateVersion = "25.11";
    preferences = {
      hostname = "gru";
      niri.renderDrmDevice = "/dev/dri/by-path/pci-0000:00:02.0-render";
    };
    features.apps.enable = true;
    features.solaar = {
      enable = true;
      # Logi Options+ has no Linux build, so it cannot send the mouse back to
      # Windows when the keyboard's Easy-Switch key is pressed here. The MX Keys
      # Mini (C2A1F3DE) reports CHANGE_HOST before it leaves, with data[0] set
      # to the host being LEFT (1 = gru), not the target, so with two hosts
      # the target is implied: send the MX Master 4 (64E42C7A) to host 0
      # (VILGAX, Windows). Needs rework if a third host is paired.
      rules = ''
        %YAML 1.3
        ---
        - Device: C2A1F3DE
        - Feature: CHANGE_HOST
        - TestBytes: [0, 1, 1, 1]
        - Set: [64E42C7A, change-host, 0]
        ...
      '';
    };
    features.display-mirror.enable = lib.mkDefault (lib.elem "niri" config.desktop-session.compositors);
    features.deploy-rs.initiator.enable = true;
    sops = {
      secrets.${secrets.browsec} = {
        owner = "root";
        restartUnits = ["browsec-headless.service"];
      };
      defaultSopsFile = secrets.file;
      defaultSopsFormat = "yaml";
      age.keyFile = "${config.users.users.${config.preferences.user.name}.home}/.config/sops/age/keys.txt";
    };

    services = {
      browsec-headless = {
        enable = true;
        desktop = {
          enable = true;
          user = config.preferences.user.name;
        };
        auth = {
          credentialsFile = config.sops.secrets.${secrets.browsec}.path;
          sourceCountry = "ru";
          autoLogin = true;
          autoRelogin = true;
        };
      };
      xserver.videoDrivers = [
        "modesetting"
        "nvidia"
      ];
      # Reaches tai-lung over the tailnet; inbound ports at its ISP are filtered.
      tailscale = {
        enable = true;
        useRoutingFeatures = "client";
      };
      fstrim.enable = true;
      fwupd.enable = true;
      thermald.enable = true;
    };
    zramSwap.enable = true;
    hardware.graphics.enable = true;

    hardware.nvidia = {
      open = false;
      package = config.boot.kernelPackages.nvidiaPackages.production;
      modesetting.enable = true;

      powerManagement = {
        enable = true;
        finegrained = true;
      };
      dynamicBoost.enable = true;
      nvidiaSettings = true;

      prime = {
        offload = {
          enable = true;
          enableOffloadCmd = true;
        };
        sync.enable = lib.mkDefault false;
        intelBusId = "PCI:0:2:0";
        nvidiaBusId = "PCI:1:0:0";
      };
    };

    boot = {
      kernelPackages = pkgs.linuxPackages_latest;

      loader = {
        limine = {
          enable = true;
          efiSupport = true;
          biosSupport = false;
          efiInstallAsRemovable = false;
          enableEditor = false;
          maxGenerations = 10;
        };
        efi.canTouchEfiVariables = true; # let NixOS add a boot entry
      };

      supportedFilesystems.ntfs = true;
    };

    xdg.portal.extraPortals = [pkgs.xdg-desktop-portal-gtk];
    xdg.portal.enable = true;
    features.wireguard.interfaces.wg0.envSecret = secrets.wg0;
  };
}
