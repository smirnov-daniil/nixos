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
  withCleanup = {
    imports = [self.modules.nixos.nh-clean];
    programs.nh.enable = true;
    programs.nh.clean.enable = true;
  };
  configured =
    (evaluate {
      imports = with modules; [self.modules.nixos.environment withCleanup self.modules.nixos.niri self.modules.nixos.umbriel self.modules.nixos.quickshell self.modules.nixos.foot self.modules.nixos.chromium self.modules.nixos.display-mirror self.modules.nixos.solaar deploy-rs-initiator rex-session self.modules.nixos.intel];
      features.environment.enable = true;
      features.user-account.name = "alice";
      desktop.enable = true;
      desktop.panel.quickshell.enable = true;
      programs.niri.enable = true;
      programs.umbriel.enable = true;
      services.displayManager.defaultSession = "niri";
      desktop-session = {
        autostart = ["common-start" "compat-start"];
        niri.autostart = lib.mkBefore ["only-niri"];
        niri.renderDrmDevice = "/dev/dri/test-device";
        niri.binds."Mod+F8".spawn = ["old-action"];
      };
      users.groups.extra = {};
      users.users.bob.isNormalUser = true;
      environment.shellPackage = pkgs.bashInteractive;
      programs.nh.package = pkgs.nh;
      users.users.alice.extraGroups = ["extra"];
      programs.solaar.enable = true;
      desktop.chromium.primary = true;
      desktop.foot.primary = true;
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
        enable = true;
        driver = "xe";
        vaapiDriver = "intel-vaapi-driver";
        enableHybridCodec = true;
      };
    }).config;
  disabled =
    (evaluate {
      imports = with modules; [self.modules.nixos.environment self.modules.nixos.nh-clean self.modules.nixos.display-mirror self.modules.nixos.solaar deploy-rs-initiator rex-session self.modules.nixos.intel];
      features.environment.enable = true;
      features.deploy-rs.initiator.package = pkgs.hello;
      features.solaar.rules = "---\n";
      users.users.ds2.extraGroups = lib.mkDefault ["wheel"];
      custom-hardware.intelgpu.enable = true;
      custom-hardware.intelgpu.loadInInitrd = false;
    }).config;
  account =
    (evaluate {
      imports = [self.modules.nixos.user-account];
      features.user-account.enable = true;
      features.user-account.name = "alice";
      networking.networkmanager.enable = true;
    }).config;
  recovery = overrides:
    (evaluate {
      imports = [self.modules.nixos.always-on overrides];
    }).config;
  active = recovery {profiles.alwaysOn.enable = true;};
  inactive = recovery {};
  custom = recovery {
    profiles.alwaysOn.enable = true;
    systemd.settings.Manager.RuntimeWatchdogSec = "60s";
  };
  power = active.systemd.settings.Manager;
  sleep = active.systemd.sleep.settings.Sleep;
  login = active.services.logind.settings.Login;
  clean = (evaluate withCleanup).config;
  rejects = message: module:
    lib.any (check: !check.assertion && lib.hasInfix message check.message) (evaluate module).config.assertions;
  services = configured.systemd.user.services;
  graphics = configured.hardware.graphics;
  hybrid = packages: packages.intel-vaapi-driver.override {enableHybridCodec = true;};
  kanshi = lib.findSingle (p: lib.isDerivation p && p.name == "kanshi-session") null null configured.desktop-session.niri.autostart;
  mirror = lib.findSingle (p: p.name == "display-mirror") null null configured.environment.systemPackages;
in
  assert active.boot.kernel.sysctl."kernel.panic" == 10 && power.RuntimeWatchdogSec == "30s" && power.RebootWatchdogSec == "5min";
  assert lib.all (key: sleep.${key} == "no") ["AllowSuspend" "AllowHibernation" "AllowHybridSleep" "AllowSuspendThenHibernate"];
  assert lib.all (key: login.${key} == "ignore") ["HandleLidSwitch" "HandleLidSwitchDocked" "HandleLidSwitchExternalPower" "HandlePowerKey" "HandleSuspendKey" "IdleAction"];
  assert custom.systemd.settings.Manager.RuntimeWatchdogSec == "60s";
  assert !(inactive.systemd.settings.Manager ? RuntimeWatchdogSec)
  && !(inactive.systemd.sleep.settings.Sleep ? AllowSuspend)
  && !(inactive.services.logind.settings.Login ? HandlePowerKey)
  && (inactive.boot.kernel.sysctl."kernel.panic" or null) != 10;
  assert account.users.users.alice.isNormalUser && account.users.users.alice.extraGroups == [];
  assert !account.programs.nh.enable && !account.programs.nh.clean.enable;
  assert clean.programs.nh.package == self.packages.${pkgs.stdenv.hostPlatform.system}.nh && !(clean.users.users ? ds2);
  assert !disabled.programs.nh.enable && !disabled.programs.nh.clean.enable;
  assert configured.programs.nh.package == pkgs.nh;
  assert !(lib.elem "extra" configured.users.users.bob.extraGroups);
  assert !configured.security.polkit.enablePkexecWrapper && !configured.security.wrappers.pkexec.enable;
  assert configured.users.users.alice.shell == pkgs.bashInteractive;
  assert configured.users.users.alice.extraGroups == ["extra"];
  assert disabled.users.users.ds2.extraGroups == ["wheel"];
  assert configured.desktop.browser == pkgs.chromium;
  assert configured.desktop-session.environment.TERMINAL == lib.getExe pkgs.foot;
  assert lib.elem pkgs.hello configured.environment.systemPackages && !lib.elem pkgs.hello disabled.environment.systemPackages;
  assert services.rex.serviceConfig.ExecStart == "${rex}/bin/rex server run";
  assert services.solaar.unitConfig.ConditionUser == "bob" && services.solaar-rules.unitConfig.ConditionUser == "bob";
  assert configured.hardware.logitech.wireless.enable;
  assert rejects "features.solaar.user" {
    imports = [self.modules.nixos.solaar];
    programs.solaar.enable = true;
    features.solaar = {
      rules = "---\n";
      user = "unknown";
    };
  };
  assert !(disabled.systemd.user.services ? rex);
  assert !(disabled.systemd.user.services ? solaar) && !(disabled.systemd.user.services ? solaar-rules);
  assert !disabled.hardware.logitech.wireless.enable;
  assert configured.desktop-session.autostart == ["common-start" "compat-start"];
  assert configured.desktop-session.niri.renderDrmDevice == "/dev/dri/test-device";
  assert configured.desktop-session.niri.binds."Mod+F8".spawn == ["old-action"];
  assert configured.desktop-session.niri.binds ? "Mod+F11" && disabled.desktop-session.niri.autostart == [];
  assert lib.elem "xe" configured.boot.initrd.kernelModules && !lib.elem "i915" disabled.boot.initrd.kernelModules;
  assert rejects "Intel Xe" {
    imports = [self.modules.nixos.intel];
    custom-hardware.intelgpu.enable = true;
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
