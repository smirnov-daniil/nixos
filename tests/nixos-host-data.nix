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
    packages = self.packages.${system};
    aku = self.nixosConfigurations.aku.config;
    host = import ../hosts/aku;
    evaluate = data:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules =
          lib.attrValues self.modules.nixos
          ++ [
            self.nixosModules.aku-hardware
            {config = data;}
          ];
      }).config;
    rejects = modules: prefix: let
      cfg =
        (inputs.nixpkgs.lib.nixosSystem {
          inherit system;
          modules =
            modules
            ++ [
              {
                boot.isContainer = true;
                system.stateVersion = "25.11";
              }
            ];
        }).config;
    in
      lib.any (check: !check.assertion && lib.hasPrefix prefix check.message) cfg.assertions;
    wslDenied = settings:
      rejects [
        self.modules.nixos.wsl
        self.modules.nixos.personal
        {
          wsl.enable = true;
          profiles.personal.enable = true;
        }
        settings
      ] "WSL grants wheel";
    personal = {
      profiles.system.enable = true;
      profiles.personal.enable = true;
      preferences.user.name = "alice";
      nix.optimise.automatic = false;
      nix.settings.max-jobs = 2;
      programs.nix-ld.enable = false;
      programs.nix-index-database.comma.enable = false;
    };
    unprivileged = evaluate personal;
    admin = evaluate (personal
      // {
        access.wheel = true;
        users.users.alice.extraGroups = ["video"];
      });
    noClean = evaluate (lib.recursiveUpdate host {programs.nh.clean.enable = false;});
    other = evaluate (lib.recursiveUpdate host {
      time.timeZone = "Asia/Tokyo";
      preferences.user.name = "alice";
      programs.nh.package = pkgs.nh;
      environment.bundleShell = pkgs.bashInteractive;
      environment.editorPackage = packages.helix;
      access.incusAdmin = false;
      features.deploy-rs.initiator.enable = false;
    });
    disabled = evaluate (lib.recursiveUpdate host {
      preferences.user.name = "bob";
      environment.editorPackage = packages.helix;
      access.incusAdmin = false;
      virtualisation.incus.enable = false;
    });
    client = cfg: lib.elem cfg.features.deploy-rs.initiator.package cfg.environment.systemPackages;
  in {
    checks.nixos-host-data = assert wslDenied {};
    assert !unprivileged.nix.optimise.automatic && unprivileged.nix.settings.max-jobs == 2;
    assert !unprivileged.programs.nix-ld.enable && !unprivileged.programs.nix-index-database.comma.enable;
    assert lib.elem "alice" admin.users.groups.wheel.members && lib.elem "video" admin.users.users.alice.extraGroups;
    assert !lib.elem "alice" unprivileged.users.groups.wheel.members;
    assert wslDenied {access.wheel = false;};
    assert wslDenied {
      access.wheel = true;
      wsl.defaultUser = "other";
    };
    assert rejects [self.modules.nixos.wsl-no-wifi {features.wsl-no-wifi.enable = true;}] "wsl-no-wifi requires WSL";
    assert rejects [self.modules.nixos.vm {access.incusAdmin = true;}] "access.incusAdmin requires Incus";
    assert noClean.programs.nh.enable && !noClean.programs.nh.clean.enable && noClean.programs.nh.package == packages.nh && aku.programs.nh.package == packages.nh;
    assert disabled.features.vm.adminUser == null && disabled.wsl.defaultUser == "bob";
    assert !(lib.elem "incus-admin" disabled.users.users.bob.extraGroups) && !(disabled.networking.firewall.interfaces ? incusbr0);
    assert aku.networking.hostName == "aku" && aku.wsl.defaultUser == aku.preferences.user.name;
    assert aku.networking.wireless.iwd.enable;
    assert aku.features.vm.adminUser == aku.wsl.defaultUser && aku.virtualisation.incus.enable;
    assert lib.all (group: lib.elem group aku.users.users.${aku.wsl.defaultUser}.extraGroups) ["incus-admin" "wheel" "networkmanager"];
    assert client aku && aku.programs.nh.clean.enable;
    assert other.programs.nh.package == pkgs.nh;
    assert other.wsl.defaultUser == "alice" && !(other.users.users ? ds2);
    assert other.environment.editorPackage == packages.helix;
    assert other.environment.bundleShell == pkgs.bashInteractive;
    assert other.users.users.alice.shell == other.environment.shellPackage;
    assert other.features.vm.adminUser == null && !(lib.elem "incus-admin" other.users.users.alice.extraGroups);
    assert other.time.timeZone == "Asia/Tokyo";
    assert other.virtualisation.incus.enable && !client other;
      builtins.seq other.system.build.toplevel.drvPath (pkgs.runCommand "nixos-host-data" {} ''
        export HOME="$TMPDIR"
        ${lib.getExe other.users.users.alice.shell} -c 'test "$EDITOR" = ${lib.getExe packages.helix}'
        touch "$out"
      '');
  };
}
