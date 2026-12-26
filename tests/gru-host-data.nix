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
    inherit (import ./_gru.nix {inherit lib self inputs;}) data configure evaluate fixture minimal variant;
    gru = self.nixosConfigurations.gru.config;
    client = cfg: enabled: let
      initiator = cfg.features.deploy-rs.initiator or {};
      package = initiator.package or self.packages.${system}.deploy-rs;
    in
      (initiator.enable or false)
      == enabled
      && lib.elem package cfg.environment.systemPackages == enabled;
    matches = host: cfg:
      cfg.networking.hostName
      == "gru"
      && cfg.time.timeZone == (host.settings.time.timeZone or null)
      && client cfg (host.settings.features.deploy-rs.initiator.enable or false)
      && cfg.desktop-session.compositors == host.sessions
      && cfg.security.polkit.enablePkexecWrapper == host.local.polkitExec
      && (
        if builtins.elem "solaar" host.modules
        then cfg.features.solaar.user == cfg.preferences.user.name
        else !(cfg.features ? solaar)
      );
    stripped = (evaluate minimal).config;
    rejected = host: !(builtins.tryEval (configure {inherit host;})).success;
    invalid = [
      {sessions = [];}
      {sessions = ["niri" "niri"];}
      {sessions = ["unknown"];}
      {sessions = "niri";}
      {roles.terminal = null;}
      {roles.browser = "missing";}
      {roles.notifications = "missing";}
      {roles.bypass = "browsec-media";}
      {roles.mesh = "unknown";}
      {local.polkitExec = "true";}
      {local.tunnels = ["wg0" "wg0"];}
      {local.tunnels = ["../wg0"];}
      {local.meshRouting = "server";}
      {local.bypassSource = "bad";}
      {local.solaar.keyboard = "device\n";}
      {local.solaar.mouse = fixture.local.solaar.keyboard;}
      {local.solaar.from = fixture.local.solaar.to;}
      {local.solaar.to = 2;}
      {local.solaar.rules = "other";}
      {settings.desktop-session.terminalPackage = "foot";}
      {settings.desktop-session.compositors = ["niri"];}
      {settings.security.polkit.enablePkexecWrapper = true;}
      {settings.services.tailscale.enable = true;}
      {settings.services.browsec-headless.enable = true;}
      {settings.sops.secrets.other.owner = "root";}
      {settings.features.solaar.user = "root";}
      {settings.features.wireguard.interfaces.wg0.envSecret = "other";}
      {settings.features.mesh.trustInterface = true;}
    ];
    niriActive = cfg: let
      session = cfg.desktop-session.niri;
    in
      session.renderDrmDevice
      == "/dev/dri/by-path/pci-0000:00:02.0-render"
      && cfg.features.display-mirror.enable
      && session.binds ? "Mod+P"
      && lib.any (p: p.name or null == "kanshi-session") session.autostart;
    noMirror = cfg:
      !cfg.features.display-mirror.enable
      && cfg.desktop-session.niri.autostart == []
      && !(cfg.desktop-session.niri.binds ? "Mod+P")
      && !lib.any (p: lib.elem p.name ["display-mode" "display-mirror"]) cfg.environment.systemPackages;
    checkOrder = sessions: let
      cfg = (variant {inherit sessions;}).config;
    in
      cfg.desktop-session.compositors
      == sessions
      && cfg.services.displayManager.defaultSession == builtins.head sessions
      && cfg.programs.niri.enable
      && cfg.programs.umbriel.enable
      && niriActive cfg;
    changed =
      (variant {
        settings = {
          zramSwap.enable = false;
          features.deploy-rs.initiator.enable = false;
        };
        local = {
          wheel = false;
          tunnels = ["wg0"];
        };
      }).config;
    first = variant {
      sessions = ["niri"];
      settings = {
        zramSwap.enable = true;
        features.deploy-rs.initiator.enable = true;
      };
      roles = {
        terminal = "ghostty";
        browser = "chromium";
        notifications = "quickshell";
      };
      local = {
        polkitExec = true;
        tunnels = [];
      };
    };
    niri = first.config;
    override = settings: (first.extendModules {modules = [settings];}).config;
    manual = override {features.display-mirror.enable = false;};
    switched = override {desktop-session.compositors = lib.mkForce ["umbriel"];};
    check = assert lib.all (extra: rejected (lib.recursiveUpdate fixture extra)) invalid;
    assert rejected (fixture // {local = removeAttrs fixture.local ["polkitExec"];});
    assert rejected (fixture // {roles = removeAttrs fixture.roles ["terminal"];});
    assert rejected (fixture // {modules = lib.remove "desktop" fixture.modules;});
    assert matches data gru && matches minimal stripped;
    assert !(stripped.features ? deploy-rs) && !(stripped.features ? display-mirror) && !(stripped.features ? wireguard);
    assert stripped.sops.secrets == {} && !stripped.programs.solaar.enable;
    assert niri.zramSwap.enable && client niri true;
    assert !changed.zramSwap.enable && client changed false;
    assert lib.all checkOrder [["niri" "umbriel"] ["umbriel" "niri"]];
    assert niriActive niri && noMirror manual && manual.desktop-session.niri.renderDrmDevice != null;
    assert noMirror switched && switched.desktop-session.niri.renderDrmDevice == null;
    assert niri.desktop-session.terminalPackage == self.packages.${system}.ghostty;
    assert niri.desktop-session.browserPackage == pkgs.chromium && niri.environment.sessionVariables.BROWSER == lib.getExe pkgs.chromium;
    assert niri.security.wrappers.pkexec.enable && niri.security.wrappers.pkexec.setuid && !(niri.desktop-session.quickshellPackage ? notificationDaemon);
    assert !(niri.networking.networkmanager.ensureProfiles.profiles ? wg0) && !(builtins.hasAttr (import ../hosts/_secrets.nix).gru.wg0 niri.sops.secrets);
    assert noMirror changed && changed.desktop-session.niri.renderDrmDevice == null;
    assert !changed.programs.niri.enable && changed.programs.umbriel.enable && changed.services.displayManager.defaultSession == "umbriel";
    assert !changed.security.polkit.enablePkexecWrapper && !changed.security.wrappers.pkexec.enable;
    assert changed.security.polkit.enable && changed.security.soteria.enable;
    assert !(lib.elem "wheel" changed.users.users.${changed.preferences.user.name}.extraGroups);
    assert changed.desktop-session.terminalPackage == pkgs.foot && changed.environment.sessionVariables.TERMINAL == lib.getExe pkgs.foot;
    assert changed.desktop-session.browserPackage == null && !(changed.environment.sessionVariables ? BROWSER);
    assert changed.desktop-session.quickshellPackage ? notificationDaemon;
    assert !changed.services.tailscale.enable && changed.features.mesh.link == null;
    assert changed.networking.networkmanager.ensureProfiles.profiles ? wg0 && !lib.elem "wg0" changed.networking.firewall.trustedInterfaces;
    assert !(changed.services ? browsec-headless) && !(changed.sops.secrets ? "browsec/credentials");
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
