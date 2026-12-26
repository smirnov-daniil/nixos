{
  lib,
  self,
}: {
  directory,
  host ? import directory,
  profiles ? {
    system = import ../../profiles/system.nix;
    personal = import ../../profiles/personal.nix;
  },
}: let
  name = builtins.baseNameOf directory;
  check = condition: message: lib.assertMsg condition "${name}: ${message}";
  fields = where: allowed: attrs: let
    unknown = lib.subtractLists allowed (builtins.attrNames attrs);
  in
    check (builtins.isAttrs attrs) "${where} must be a set"
    && check (unknown == []) "unexpected ${where} fields: ${lib.concatStringsSep ", " unknown}";
  names = where: allowed: values:
    check (builtins.isList values && lib.all builtins.isString values) "${where} must be a list of names"
    && check (lib.allUnique values) "duplicate ${where}"
    && lib.all (value: check (builtins.elem value allowed) "unknown ${where}: ${value}") values;

  profileNames = host.profiles or [];
  selected = map (key: profiles.${key}) profileNames;
  shared = ["modules" "roles" "settings"];
  sharedModules = ["net" "nix" "environment" "nh-clean"];
  desktopModules = ["desktop" "display-mirror" "apps" "solaar"];
  hostModules = sharedModules ++ desktopModules ++ ["wsl" "wsl-no-wifi" "vm" "deploy-rs-initiator" "intel" "wireguard"];
  validProfile = profile:
    fields "profile" shared profile
    && names "profile modules" sharedModules (profile.modules or []);
  modules = lib.concatMap (source: source.modules or []) (selected ++ [host]);
  has = key: builtins.elem key modules;
  desktop = has "desktop";
  local = host.local or {};
  wheel = local.wheel or false;
  incusAdmin = local.incusAdmin or false;

  allowed =
    ["system.stateVersion"]
    ++ lib.optional (has "net") "networking.networkmanager.enable"
    ++ lib.optional (has "environment") "preferences.user.name";
  hostAllowed =
    allowed
    ++ lib.optional (has "deploy-rs-initiator") "features.deploy-rs.initiator.enable"
    ++ lib.optional (has "apps") "features.apps.enable"
    ++ lib.optional (has "solaar") "features.solaar.enable"
    ++ lib.optionals desktop [
      "time.timeZone"
      "desktop-session.loginManager"
      "services.fstrim.enable"
      "services.fwupd.enable"
      "services.thermald.enable"
      "zramSwap.enable"
    ];
  validate = import ../../lib/settings.nix {inherit lib;};
  profileSettings = key: validate allowed (profiles.${key}.settings or {});
  hostSettings = validate hostAllowed (host.settings or {});
  settings = map profileSettings profileNames ++ [hostSettings];
  unique = path:
    check (lib.count (lib.hasAttrByPath (lib.splitString "." path)) settings <= 1) "duplicate settings.${path}";

  defaults = map (profile: profile.roles or {}) selected;
  roles = lib.foldl' (a: b: a // b) {} defaults // (host.roles or {});
  roleNames =
    lib.optionals (has "environment") ["shell" "editor"]
    ++ lib.optionals desktop ["terminal" "browser" "notifications"];
  validRoles = source:
    fields "roles" roleNames source
    && check (!(source ? shell) || builtins.elem source.shell ["zsh" "bash"]) "unknown roles.shell"
    && check (!(source ? terminal) || builtins.elem source.terminal ["ghostty" "foot"]) "unknown roles.terminal"
    && check (!(source ? browser) || builtins.elem source.browser ["zen" "chromium" null]) "unknown roles.browser"
    && check (!(source ? notifications) || builtins.elem source.notifications ["quickshell" "mako"]) "unknown roles.notifications"
    && check (!(source ? editor) || builtins.elem source.editor (import ../../packages/environment/_editors.nix).names) "unknown roles.editor";
  validRole = key:
    check (lib.count (builtins.hasAttr key) defaults <= 1) "multiple profiles set roles.${key}"
    && check (builtins.hasAttr key roles) "missing roles.${key}";
  component = key:
    if key == "desktop"
    then self.nixosModules.desktop-components
    else self.nixosModules.${key};
  components = source: map component (source.modules or []);
  profileModule = key:
    lib.setDefaultModuleLocation "profiles/${key}.nix" {
      imports = components profiles.${key};
      config = profileSettings key;
    };
  hostModule = lib.setDefaultModuleLocation "hosts/${name}/default.nix" {
    imports = map profileModule profileNames ++ lib.optional wheel self.nixosModules.user-wheel;
    config = hostSettings;
  };
  imports =
    if has "wsl"
    then components host ++ [hostModule]
    else [hostModule] ++ components host;
  session = {pkgs, ...}: let
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
    adapters = import ../../packages/_desktop-roles.nix {inherit lib;};
    selected = adapters.select {inherit packages pkgs;} {inherit (roles) terminal browser;};
  in {
    security.polkit.enablePkexecWrapper = local.polkitExec;
    desktop-session = {
      inherit (roles) notifications;
      compositors = host.sessions;
      terminalPackage = lib.mkDefault selected.terminalPackage;
      browserPackage = lib.mkDefault selected.browserPackage;
    };
    xdg.portal = {
      enable = true;
      extraPortals = [pkgs.xdg-desktop-portal-gtk];
    };
  };
  environment = {pkgs, ...}: let
    packages = self.packages.${pkgs.stdenv.hostPlatform.system};
    shells = {
      zsh = packages.zsh;
      bash = pkgs.bashInteractive;
    };
  in {
    environment.bundleShell = lib.mkDefault shells.${roles.shell};
    environment.editorPackage = lib.mkDefault packages.${roles.editor};
  };
in
  assert fields "host" (shared ++ ["platform" "profiles" "local" "sessions"]) host;
  assert check (host.platform or null == "nixos") "expected platform = nixos";
  assert names "profiles" (builtins.attrNames profiles) profileNames;
  assert lib.all validProfile selected;
  assert names "modules" hostModules (host.modules or []);
  assert check (lib.allUnique modules) "duplicate modules across profiles or host";
  assert fields "local" (["wheel" "incusAdmin"] ++ lib.optional desktop "polkitExec") local;
  assert check (desktop || lib.intersectLists modules desktopModules == []) "desktop integration requires desktop";
  assert check (!desktop || (!has "wsl" && has "environment")) "desktop requires a native environment";
  assert check (!desktop || (builtins.isBool (local.polkitExec or null))) "desktop requires explicit local.polkitExec";
  assert check (!desktop || (names "sessions" ["niri" "umbriel"] (host.sessions or []) && host.sessions or [] != [])) "expected one or more sessions";
  assert check (desktop || !(host ? sessions)) "sessions require desktop";
  assert check (builtins.isBool wheel) "local.wheel must be a boolean";
  assert check (builtins.isBool incusAdmin) "local.incusAdmin must be a boolean";
  assert check (!wheel || has "environment") "local.wheel requires environment";
  assert check (!has "wsl" || wheel) "WSL grants wheel to the default user and requires local.wheel = true";
  assert check (!has "wsl-no-wifi" || has "wsl") "wsl-no-wifi requires wsl";
  assert check (!incusAdmin || (has "vm" && has "environment")) "local.incusAdmin requires vm and environment";
  assert lib.all validRoles (defaults ++ [(host.roles or {})]);
  assert lib.all validRole roleNames;
  assert builtins.deepSeq settings (lib.all unique hostAllowed); {
    imports =
      imports
      ++ lib.optional (has "environment") environment
      ++ lib.optional desktop session
      ++ lib.optional incusAdmin ({config, ...}: {
        features.vm.adminUser = config.preferences.user.name;
      });
    networking.hostName = name;
  }
