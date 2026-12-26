{
  evaluate,
  lib,
  pkgs,
  self,
}: let
  modules = self.nixosModules;
  rex = pkgs.symlinkJoin {
    name = "alternate-rex";
    paths = [self.packages.${pkgs.stdenv.hostPlatform.system}.rex];
  };
  configured =
    (evaluate {
      imports = with modules; [user-environment desktop-session display-mirror solaar deploy-rs-initiator rex-session intel];
      preferences = {
        user.name = "alice";
        autostart = ["compat-start"];
        niri.autostart = ["only-niri"];
        niri.renderDrmDevice = "/dev/dri/test-device";
        niri.binds."Mod+F8".spawn = ["old-action"];
      };
      users.groups.extra = {};
      users.users.bob.isNormalUser = true;
      user-environment = {
        shellPackage = pkgs.bashInteractive;
        nhPackage = pkgs.nh;
        extraGroups = ["extra"];
      };
      programs.zen-browser.package = pkgs.chromium;
      desktop-session = {
        compositors = ["niri" "umbriel"];
        terminalPackage = pkgs.foot;
        autostart = lib.mkBefore ["common-start"];
        niri.renderDrmDevice = lib.mkDefault "/dev/dri/default-device";
      };
      features = {
        deploy-rs.initiator = {
          enable = true;
          package = pkgs.hello;
        };
        rex-session = {
          enable = true;
          user = "alice";
          package = rex;
        };
        solaar = {
          enable = true;
          user = "bob";
          rules = "---\n";
        };
        display-mirror = {
          enable = true;
          internalOutput = "eDP-2";
          extendedPosition = "2560,0";
          shortcut = "Mod+F11";
        };
      };
      custom-hardware.intelgpu = {
        driver = "xe";
        vaapiDriver = "intel-vaapi-driver";
        enableHybridCodec = true;
      };
    }).config;
  disabled =
    (evaluate {
      imports = with modules; [user-environment display-mirror solaar deploy-rs-initiator rex-session intel];
      features.deploy-rs.initiator.package = pkgs.hello;
      features.solaar.rules = "---\n";
      users.users.ds2.extraGroups = lib.mkDefault ["wheel"];
      custom-hardware.intelgpu.loadInInitrd = false;
    }).config;
  account =
    (evaluate {
      imports = [modules.user-account];
      preferences.user.name = "alice";
      networking.networkmanager.enable = true;
    }).config;
  admin =
    (evaluate {
      imports = with modules; [user-wheel user-environment];
      preferences.hostname = "legacy";
      preferences.user.name = "alice";
      networking.networkmanager.enable = false;
      programs.nh.package = pkgs.nh;
    }).config;
  wheel =
    (evaluate {
      imports = [modules.user-wheel];
      preferences.user.name = "alice";
      networking.networkmanager.enable = true;
    }).config;
  clean = (evaluate modules.nh-clean).config;
  nhPackage = settings:
    (evaluate {
      imports = [modules.user-environment settings];
    }).config.programs.nh.package;
  general =
    (evaluate {
      imports = [modules.general];
      networking.networkmanager.enable = true;
    }).config;
  rejects = message: module:
    lib.any (check: !check.assertion && lib.hasInfix message check.message) (evaluate module).config.assertions;
  desktop = (evaluate modules.desktop).config;
  services = configured.systemd.user.services;
  graphics = configured.hardware.graphics;
  hybrid = packages: packages.intel-vaapi-driver.override {enableHybridCodec = true;};
  kanshi = lib.findSingle (p: lib.isDerivation p && p.name == "kanshi-session") null null configured.preferences.niri.autostart;
  mirror = lib.findSingle (p: p.name == "display-mirror") null null configured.environment.systemPackages;
in
  assert account.users.users.alice.isNormalUser && account.users.users.alice.extraGroups == [];
  assert !account.programs.nh.enable && !account.programs.nh.clean.enable;
  assert wheel.users.users.alice.extraGroups == ["wheel" "networkmanager"];
  assert !wheel.programs.nh.enable;
  assert clean.programs.nh.clean.enable && !(clean.users.users ? ds2);
  assert admin.users.users.alice.extraGroups == ["wheel"];
  assert admin.networking.hostName == "legacy";
  assert admin.programs.nh.package == pkgs.nh && admin.user-environment.nhPackage == pkgs.nh;
  assert configured.programs.nh.package == pkgs.nh;
  assert nhPackage {user-environment.nhPackage = lib.mkDefault pkgs.nh;} == pkgs.nh;
  assert nhPackage {
    user-environment.nhPackage = lib.mkDefault pkgs.hello;
    programs.nh.package = pkgs.nh;
  }
  == pkgs.nh;
  assert nhPackage {
    programs.nh.package = lib.mkDefault pkgs.hello;
    user-environment.nhPackage = pkgs.nh;
  }
  == pkgs.nh;
  assert !(lib.elem "extra" configured.users.users.bob.extraGroups);
  assert desktop.time.timeZone == "Europe/Moscow" && desktop.networking.networkmanager.enable;
  assert desktop.security.polkit.enablePkexecWrapper && desktop.security.wrappers.pkexec.enable && desktop.security.wrappers.pkexec.setuid;
  assert general.programs.nh.enable && general.programs.nh.clean.enable;
  assert general.programs.nh.clean.extraArgs == "--keep 5 --keep-since 7d";
  assert general.programs.nh.package == self.packages.${pkgs.stdenv.hostPlatform.system}.nh;
  assert general.programs.nix-ld.enable && general.networking.nftables.enable;
  assert configured.users.users.alice.shell == pkgs.bashInteractive;
  assert configured.users.users.alice.extraGroups == ["extra"];
  assert disabled.user-environment.extraGroups == [];
  assert disabled.users.users.ds2.extraGroups == [];
  assert lib.all (g: lib.elem g general.users.users.ds2.extraGroups) ["wheel" "networkmanager"];
  assert configured.desktop-session.browserPackage == pkgs.chromium;
  assert configured.environment.sessionVariables.TERMINAL == lib.getExe pkgs.foot;
  assert lib.elem pkgs.hello configured.environment.systemPackages && !lib.elem pkgs.hello disabled.environment.systemPackages;
  assert services.rex.serviceConfig.ExecStart == "${rex}/bin/rex server run";
  assert services.solaar.unitConfig.ConditionUser == "bob" && services.solaar-rules.unitConfig.ConditionUser == "bob";
  assert configured.hardware.logitech.wireless.enable;
  assert rejects "features.solaar.user" {
    imports = [modules.solaar];
    features.solaar = {
      enable = true;
      rules = "---\n";
      user = "unknown";
    };
  };
  assert !(disabled.systemd.user.services ? rex);
  assert !(disabled.systemd.user.services ? solaar) && !(disabled.systemd.user.services ? solaar-rules);
  assert !disabled.hardware.logitech.wireless.enable;
  assert configured.preferences.autostart == ["common-start" "compat-start"];
  assert configured.desktop-session.autostart == configured.preferences.autostart;
  assert configured.desktop-session.niri.renderDrmDevice == "/dev/dri/test-device";
  assert configured.desktop-session.niri.binds."Mod+F8".spawn == ["old-action"];
  assert configured.preferences.niri.binds ? "Mod+F11" && disabled.preferences.niri.autostart == [];
  assert lib.elem "xe" configured.boot.initrd.kernelModules && !lib.elem "i915" disabled.boot.initrd.kernelModules;
  assert rejects "Intel Xe" {
    imports = [modules.intel];
    custom-hardware.intelgpu.driver = "xe";
    boot.kernelPackages = pkgs.linuxPackages_6_6;
  };
  assert lib.elem (hybrid pkgs) graphics.extraPackages && !lib.elem pkgs.intel-media-driver graphics.extraPackages;
  assert lib.elem (hybrid pkgs.driversi686Linux) graphics.extraPackages32 && !lib.elem pkgs.driversi686Linux.intel-media-driver graphics.extraPackages32;
    pkgs.runCommand "module-compatibility" {} ''
      kdl=${configured.programs.niri.package}/niri-config.kdl
      toml=${configured.environment.etc."xdg/umbriel/config.toml".source}
      for key in common-start compat-start; do
        grep -Fq "$key" "$kdl"
        grep -Fq "$key" "$toml"
      done
      for key in only-niri old-action test-device kanshi-session; do
        grep -Fq "$key" "$kdl"
        if grep -Fq "$key" "$toml"; then exit 1; fi
      done
      grep -Fq eDP-2 ${lib.getExe mirror}
      config=$(awk '/ --config / {print $NF}' ${lib.getExe kanshi})
      grep -Fq 'output eDP-2 enable position 0,0' "$config"
      grep -Fq 'output * enable position 2560,0' "$config"
      touch "$out"
    ''
