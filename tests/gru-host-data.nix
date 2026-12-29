{
  inputs,
  self,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    system,
    ...
  }: let
    inherit (import ./_gru.nix {inherit lib self inputs;}) data evaluate fixture minimal variant;
    gru = self.nixosConfigurations.gru.config;
    client = cfg: enabled: let
      initiator = cfg.features.deploy-rs.initiator;
    in
      initiator.enable == enabled && lib.elem initiator.package cfg.environment.systemPackages == enabled;
    matches = host: cfg:
      cfg.networking.hostName
      == "gru"
      && client cfg (host.features.deploy-rs.initiator.enable or false)
      && cfg.programs.niri.enable == (host.programs.niri.enable or false)
      && cfg.programs.umbriel.enable == (host.programs.umbriel.enable or false)
      && cfg.security.polkit.enablePkexecWrapper == (host.security.polkit.enablePkexecWrapper or false)
      && cfg.features.solaar.user == (host.features.solaar.user or cfg.features.user-account.name);
    stripped = (evaluate minimal).config;
    invalidSwitch = change:
      !(builtins.tryEval (variant {features.solaar.switch = change;}).config.features.solaar.rules).success;
    niriActive = cfg: let
      session = cfg.desktop-session.niri;
    in
      session.renderDrmDevice
      != null
      && cfg.features.display-mirror.enable
      && session.binds ? "Mod+P"
      && lib.any (p: p.name or null == "kanshi-session") session.autostart;
    noMirror = cfg:
      !cfg.features.display-mirror.enable
      && !lib.any (p: p.name or null == "kanshi-session") cfg.desktop-session.niri.autostart
      && !(cfg.desktop-session.niri.binds ? "Mod+P")
      && !lib.any (p: lib.elem p.name ["display-mode" "display-mirror"]) cfg.environment.systemPackages;
    checkOrder = defaultSession: let
      cfg =
        (variant {
          programs.niri.enable = true;
          services.displayManager.defaultSession = defaultSession;
        }).config;
    in
      cfg.services.displayManager.defaultSession
      == defaultSession
      && cfg.programs.niri.enable
      && cfg.programs.umbriel.enable
      && niriActive cfg;
    changed =
      (variant {
        desktop.ghostty.primary = false;
        desktop.foot.primary = true;
        desktop.panel.provider = lib.mkForce {
          package = pkgs.waybar;
          lock = pkgs.swaylock;
        };
        desktop.notifications.external = lib.mkForce pkgs.mako;
        zramSwap.enable = false;
        features.deploy-rs.initiator.enable = false;
        access.wheel = false;
        features.wireguard.interfaces.wg0.envSecret = "wireguard/wg0-env";
      }).config;
    first = variant {
      programs.umbriel.enable = false;
      programs.niri.enable = true;
      desktop.chromium.primary = true;
      zramSwap.enable = true;
      features.deploy-rs.initiator.enable = true;
      security.polkit.enablePkexecWrapper = true;
    };
    niri = first.config;
    override = settings: (first.extendModules {modules = [settings];}).config;
    manual = override {features.display-mirror.enable = false;};
    switched = override {
      programs.niri.enable = lib.mkForce false;
      programs.umbriel.enable = lib.mkForce true;
    };
    check = assert invalidSwitch {mouse = fixture.features.solaar.switch.keyboard;};
    assert lib.hasInfix "change-host, 0]" (variant {features.solaar.switch.from = 1;}).config.features.solaar.rules;
    assert matches data gru && matches minimal stripped;
    assert !stripped.features.display-mirror.enable && stripped.features.wireguard.interfaces == {};
    assert stripped.sops.secrets == {} && !stripped.programs.solaar.enable;
    assert niri.zramSwap.enable && client niri true;
    assert !changed.zramSwap.enable && client changed false;
    assert lib.all checkOrder ["niri" "umbriel"];
    assert niriActive niri && noMirror manual && manual.desktop-session.niri.renderDrmDevice != null;
    assert niri.desktop-session.niri.renderDrmDevice == (import ../hosts/gru/_intel.nix lib).render;
    assert noMirror switched && switched.desktop-session.niri.renderDrmDevice == null;
    assert niri.desktop.terminal.package == self.packages.${system}.ghostty;
    assert niri.desktop.browser == pkgs.chromium && niri.desktop-session.environment.BROWSER == lib.getExe pkgs.chromium;
    assert niri.security.wrappers.pkexec.enable && niri.security.wrappers.pkexec.setuid && niri.desktop.panel.provider.notifications;
    assert !(niri.networking.networkmanager.ensureProfiles.profiles ? wg0) && !(niri.sops.secrets ? "wireguard/wg0-env");
    assert noMirror changed && changed.desktop-session.niri.renderDrmDevice == null;
    assert !changed.programs.niri.enable && changed.programs.umbriel.enable && changed.services.displayManager.defaultSession == "umbriel";
    assert !changed.security.polkit.enablePkexecWrapper && !changed.security.wrappers.pkexec.enable;
    assert changed.security.polkit.enable && changed.security.soteria.enable;
    assert !(lib.elem "wheel" changed.users.users.${changed.features.user-account.name}.extraGroups);
    assert changed.desktop.terminal.package == pkgs.foot && changed.desktop-session.environment.TERMINAL == lib.getExe pkgs.foot;
    assert changed.desktop.browser == null && !(changed.desktop-session.environment ? BROWSER);
    assert changed.desktop.notifications.external == pkgs.mako && !changed.desktop.panel.provider.notifications;
    assert changed.desktop.panel.provider.menu == null && changed.desktop.panel.provider.commands == {};
    assert !changed.services.tailscale.enable && changed.features.mesh.link == null;
    assert changed.networking.networkmanager.ensureProfiles.profiles ? wg0 && !lib.elem "wg0" changed.networking.firewall.trustedInterfaces;
    assert !changed.services.browsec-headless.enable && !(changed.sops.secrets ? "browsec/credentials");
    assert !(changed.environment.etc ? "browsec-desktop.json") && !(changed.users.groups ? browsec-desktop);
    assert lib.all (cfg: builtins.isString cfg.system.build.toplevel.drvPath) [stripped niri changed];
      pkgs.runCommand "gru-host-data" {
        nativeBuildInputs = [(pkgs.python3.withPackages (ps: [ps.pyyaml]))];
        rules = changed.features.solaar.rules;
      } ''
        python - <<'PY'
        import os
        import yaml

        assert yaml.safe_load(os.environ["rules"]) == [
            {"Device": "01234567"},
            {"Feature": "CHANGE_HOST"},
            {"TestBytes": [0, 1, 1, 0]},
            {"Set": ["12345678", "change-host", 1]},
        ]
        PY
        touch "$out"
      '';
  in {
    checks.gru-host-data = check;
  };
}
