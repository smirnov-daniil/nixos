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
    configuration = import ../nixos/hosts/_configuration.nix {inherit lib self;};
    packages = self.packages.${system};
    directory = ../hosts/aku;
    host = import directory;
    personal = import ../profiles/personal.nix;
    example = {
      inherit directory host;
      profiles = {
        inherit personal;
        system = import ../profiles/system.nix;
      };
    };
    rejected = args: !(builtins.tryEval (configuration args)).success;
    badHost = extra: rejected (example // {host = host // extra;});
    badProfile = extra: rejected (example // {profiles = example.profiles // {system = example.profiles.system // extra;};});
    invalid = [
      {unknown = null;}
      {platform = "openwrt";}
      {profiles = host.profiles ++ ["../system"];}
      {profiles = host.profiles ++ ["personal"];}
      {modules = host.modules ++ ["unknown"];}
      {modules = host.modules ++ ["wsl"];}
      {modules = host.modules ++ ["net"];}
      {modules = "wsl";}
      {roles.shell = "fish";}
      {roles.editor = null;}
      {roles.editor = "zsh";}
      {roles.browser = "zen";}
      {roles = [];}
      {
        local.incusAdmin = "no";
        local.wheel = true;
      }
      {sessions = [];}
      {local = host.local // {admin = true;};}
      {local.wheel = "yes";}
      {local.wheel = false;}
      {local = {};}
      {modules = ["wsl" "deploy-rs-initiator"];}
      {modules = ["wsl-no-wifi" "vm" "deploy-rs-initiator"];}
      {settings.system.stateVersion = "25.11";}
      {settings.networking.hostName = "alias";}
      {settings.preferences.hostname = "alias";}
      {settings.users.users.ds2.extraGroups = ["wheel"];}
      {settings.features.vm.adminUser = "root";}
      {settings.networking.firewall.trustedInterfaces = ["eth0"];}
      {settings.features.deploy-rs.initiator.enable._type = "override";}
      {settings.environment.shellPackage = "bash";}
      {settings.environment.editorPackage = "helix";}
      {settings.imports = [];}
      {settings = [];}
      {settings.user-environment.nhPackage = "nh";}
    ];
    invalidProfiles = [
      {local.wheel = true;}
      {profiles = ["personal"];}
      {modules = example.profiles.system.modules ++ ["user-wheel"];}
      {roles.shell = "zsh";}
      {roles.editor = "helix";}
      {settings.features.deploy-rs.initiator.enable = true;}
      {settings.security.sudo.wheelNeedsPassword = false;}
    ];
    overridden =
      example
      // {
        host = host // {roles.shell = "bash";};
        profiles = example.profiles // {personal = lib.recursiveUpdate personal {roles.shell = "fish";};};
      };
    maskedEditor =
      example
      // {
        host = host // {roles.editor = "helix";};
        profiles = example.profiles // {personal = lib.recursiveUpdate personal {roles.editor = "unknown";};};
      };
    aku = self.nixosConfigurations.aku.config;
    other =
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.nixosModules.aku-hardware
          {user-environment.nhPackage = pkgs.nh;}
          (configuration (example
            // {
              host =
                host
                // {
                  roles.shell = "bash";
                  roles.editor = "helix";
                  local = {
                    wheel = true;
                    incusAdmin = false;
                  };
                  settings.features.deploy-rs.initiator.enable = false;
                };
              profiles =
                example.profiles
                // {
                  personal = lib.recursiveUpdate personal {settings.preferences.user.name = "alice";};
                };
            }))
        ];
      }).config;
    disabled =
      (self.nixosConfigurations.aku.extendModules {
        modules = [
          ({lib, ...}: {
            preferences.user.name = lib.mkForce "bob";
            environment.editorPackage = packages.helix;
            virtualisation.incus.enable = false;
          })
        ];
      }).config;
    client = cfg: lib.elem cfg.features.deploy-rs.initiator.package cfg.environment.systemPackages;
  in {
    checks.nixos-host-data = assert lib.all badHost invalid && lib.all badProfile invalidProfiles && rejected overridden;
    assert rejected maskedEditor;
    assert disabled.environment.editorPackage == packages.helix;
    assert aku.networking.hostName == "aku" && aku.wsl.defaultUser == "ds2";
    assert aku.time.timeZone == null && aku.networking.wireless.iwd.enable;
    assert aku.features.vm.adminUser == "ds2" && aku.virtualisation.incus.enable;
    assert lib.all (group: lib.elem group aku.users.users.ds2.extraGroups) ["incus-admin" "wheel" "networkmanager"];
    assert client aku && aku.programs.nh.clean.enable;
    assert disabled.features.vm.adminUser == "bob" && disabled.wsl.defaultUser == "bob";
    assert !(lib.elem "incus-admin" disabled.users.users.bob.extraGroups) && !(disabled.networking.firewall.interfaces ? incusbr0);
    assert other.programs.nh.package == pkgs.nh;
    assert other.wsl.defaultUser == "alice" && !(other.users.users ? ds2);
    assert aku.environment.editorPackage == packages.${personal.roles.editor};
    assert other.environment.editorPackage == packages.helix;
    assert other.environment.bundleShell == pkgs.bashInteractive;
    assert other.users.users.alice.shell == other.environment.shellPackage;
    assert other.features.vm.adminUser == null && !(lib.elem "incus-admin" other.users.users.alice.extraGroups);
    assert other.virtualisation.incus.enable && !client other;
      builtins.seq other.system.build.toplevel.drvPath (pkgs.runCommand "nixos-host-data" {} ''
        export HOME="$TMPDIR"
        ${lib.getExe other.users.users.alice.shell} -c 'test "$EDITOR" = ${lib.getExe packages.helix}'
        touch "$out"
      '');
  };
}
