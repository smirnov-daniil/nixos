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
    host = {
      profiles.system.enable = true;
      profiles.personal.enable = true;
      wsl.enable = true;
      access.wheel = true;
    };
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
      features.user-account.name = "alice";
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
    enabled = evaluate (lib.recursiveUpdate host {
      features.user-account.name = "admin";
      virtualisation.incus.enable = true;
      access.incusAdmin = true;
      features.deploy-rs.initiator.enable = true;
      programs.nh.clean.enable = false;
    });
    other = evaluate (lib.recursiveUpdate host {
      virtualisation.incus.enable = true;
      time.timeZone = "Asia/Tokyo";
      features.user-account.name = "alice";
      programs.nh.package = pkgs.nh;
      environment.bundleShell = pkgs.bashInteractive;
      environment.editorPackage = packages.helix;
      features.deploy-rs.initiator.enable = false;
    });
    disabled = evaluate (lib.recursiveUpdate host {
      features.user-account.name = "bob";
      virtualisation.incus.enable = false;
    });
    incusMember = cfg: let
      user = cfg.wsl.defaultUser;
    in
      cfg.users.users.${user}.group == "incus-admin" || lib.elem user (cfg.users.groups.incus-admin.members or []);
    client = cfg: lib.elem cfg.features.deploy-rs.initiator.package cfg.environment.systemPackages;
  in {
    checks.nixos-host-data = assert wslDenied {};
    assert !unprivileged.nix.optimise.automatic && unprivileged.nix.settings.max-jobs == 2;
    assert !unprivileged.programs.nix-ld.enable && !unprivileged.programs.nix-index-database.comma.enable;
    assert lib.elem "alice" admin.users.groups.wheel.members && lib.elem "video" admin.users.users.alice.extraGroups;
    assert unprivileged.users.users.alice.group != "wheel" && !lib.elem "alice" unprivileged.users.groups.wheel.members;
    assert wslDenied {
      access.wheel = true;
      wsl.defaultUser = "other";
    };
    assert rejects [self.modules.nixos.wsl-no-wifi {features.wsl-no-wifi.enable = true;}] "wsl-no-wifi requires WSL";
    assert rejects [self.modules.nixos.vm {access.incusAdmin = true;}] "access.incusAdmin requires Incus";
    assert enabled.programs.nh.enable && !enabled.programs.nh.clean.enable && enabled.programs.nh.package == packages.nh;
    assert client enabled && enabled.features.vm.adminUser == enabled.wsl.defaultUser;
    assert incusMember enabled;
    assert disabled.features.vm.adminUser == null && disabled.wsl.defaultUser == "bob";
    assert !incusMember disabled && !(disabled.networking.firewall.interfaces ? incusbr0);
    assert other.networking.wireless.iwd.enable && !lib.elem "type:wifi" other.networking.networkmanager.unmanaged;
    assert other.programs.nh.clean.enable && other.programs.nh.package == pkgs.nh;
    assert other.wsl.defaultUser == "alice" && other.users.users.alice.isNormalUser;
    assert !(other.users.users ? ${enabled.wsl.defaultUser});
    assert other.environment.editorPackage == packages.helix;
    assert other.environment.bundleShell == pkgs.bashInteractive;
    assert other.users.users.alice.shell == other.environment.shellPackage;
    assert other.features.vm.adminUser == null && !incusMember other;
    assert other.time.timeZone == "Asia/Tokyo";
    assert other.virtualisation.incus.enable && !client other;
      builtins.seq other.system.build.toplevel.drvPath (pkgs.runCommand "nixos-host-data" {} ''
        export HOME="$TMPDIR"
        ${lib.getExe other.users.users.alice.shell} -c 'test "$EDITOR" = ${lib.getExe packages.helix} && test "$(command -v nh)" = ${lib.getExe pkgs.nh}'
        touch "$out"
      '');
  };
}
