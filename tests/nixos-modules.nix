{
  inputs,
  self,
  sanctumServiceNames,
  ...
}: {
  perSystem = {
    pkgs,
    system,
    ...
  }: let
    lib = inputs.nixpkgs.lib;
    nixosSystem = inputs.nixpkgs.lib.nixosSystem;
    stateVersion = {
      boot.isContainer = true;
      nixpkgs.config.allowUnfree = true;
      system.stateVersion = "25.11";
    };
    evaluate = module:
      nixosSystem {
        inherit system;
        modules = [module stateVersion];
      };
    evaluationCheck = name: module:
      builtins.deepSeq (map (m: (evaluate m).config.system.build.toplevel.drvPath) (lib.toList module)) (
        pkgs.runCommand "nixos-module-${name}" {} "touch $out"
      );
    hostEvaluationCheck = name: host:
      builtins.seq host.config.system.build.toplevel.drvPath (
        pkgs.runCommand "nixos-host-${name}" {} "touch $out"
      );
    sanctumLeaves = lib.genAttrs (map (name: "sanctum-${name}") sanctumServiceNames) (name: self.nixosModules.${name});
    leaves = removeAttrs self.nixosModules (builtins.attrNames aggregates ++ hostModules);
    aggregates = {
      base = self.nixosModules.base;
      deploy-rs = self.nixosModules.deploy-rs;
      sanctum = self.nixosModules.sanctum;
    };
    hostNames = (import ../tools/_sources.nix).hostNames ../.;
    hostModules = lib.concatMap (name: [name "${name}-configuration" "${name}-hardware"]) (builtins.attrNames self.nixosConfigurations);
    missing = lib.subtractLists (builtins.attrNames self.nixosModules) (hostModules ++ builtins.attrNames aggregates ++ builtins.attrNames sanctumLeaves);
    extensions = ["sanctum-core" "sanctum-media" "sanctum-media-browsec"];
    services = lib.filter (lib.hasPrefix "sanctum-") (builtins.attrNames (removeAttrs leaves extensions));
    unregistered = lib.subtractLists (builtins.attrNames sanctumLeaves) services;
    keys = map (module: module.key) (builtins.attrValues self.nixosModules);
    composition = evaluationCheck "composition" {
      desktop.enable = true;
      desktop.panel.quickshell.enable = true;
      programs.niri.enable = true;
      desktop.foot.primary = true;
      features.environment.enable = true;
      features.nix.enable = true;
      features.net.enable = true;
      programs.nh.enable = true;
      programs.nh.clean.enable = true;
      imports = with self.nixosModules; [
        self.modules.nixos.environment
        self.modules.nixos.nh-clean
        self.modules.nixos.nix
        self.modules.nixos.net
        self.modules.nixos.desktop-components
        self.modules.nixos.gtk
        self.modules.nixos.pipewire
        self.modules.nixos.niri
        self.modules.nixos.quickshell
        self.modules.nixos.foot
        self.modules.nixos.zen
        deploy-rs
        deploy-rs-initiator
        sanctum
        sanctum-nginx
        sanctum-media
        sanctum-media-browsec
      ];
    };
    inventory = assert lib.assertMsg (lib.allUnique keys) "NixOS modules must have distinct import keys.";
    assert lib.assertMsg (hostNames == lib.sort builtins.lessThan (builtins.attrNames self.nixosConfigurations ++ builtins.attrNames self.openwrtConfigurations)) "Host profiles must match NixOS and OpenWrt configurations";
    assert builtins.deepSeq self.openwrtConfigurations true;
    assert lib.assertMsg (unregistered == []) "Register Sanctum services in serviceNames: ${lib.concatStringsSep ", " unregistered}";
    assert lib.assertMsg (missing == []) "Missing nixosModules exports: ${lib.concatStringsSep ", " missing}";
    assert lib.assertMsg (sanctumServiceNames == lib.unique sanctumServiceNames) "Duplicate entry in Sanctum serviceNames.";
      pkgs.runCommand "nixos-inventory" {} "touch $out";
    secretFixture.sops = {
      defaultSopsFile = ../hosts/tai-lung/secrets/secrets.yaml;
      age.keyFile = "/tmp/age-key.txt";
    };
    sanctumFixtures = {
      croc = secretFixture;
      microbin = secretFixture;
      ttyd = secretFixture // {users.users.server.isNormalUser = true;};
      vaultwarden = secretFixture;
    };
    enableSanctum = moduleName: module: let
      name = lib.removePrefix "sanctum-" moduleName;
    in {
      imports = [module (sanctumFixtures.${name} or {})];
      sanctum.${name}.enable = true;
    };
    enabledLeaves =
      lib.mapAttrs enableSanctum sanctumLeaves
      // {
        rex = {
          imports = [self.nixosModules.rex];
          services.rex.enable = true;
        };
        rex-session = {
          imports = [self.nixosModules.rex-session];
          features.rex-session = {
            enable = true;
            user = "operator";
          };
          users.users.operator.isNormalUser = true;
        };
        sanctum-media = {
          imports = [self.nixosModules.sanctum-media ./_media-fixture.nix];
        };
        sanctum-media-browsec = {
          imports = [self.nixosModules.sanctum-media-browsec ./_media-fixture.nix];
          sanctum.media.browsec.enable = true;
          services.browsec-headless = {
            country = "de";
            auth.sourceCountry = "ru";
          };
        };
        sanctum-skinem-credentials = {
          imports = [self.nixosModules.sanctum-skinem];
          sanctum.skinem = {
            enable = true;
            localDatabase = false;
            secrets.DATABASE_URL = "skinem/database-url";
          };
          sops.defaultSopsFile = ../hosts/tai-lung/secrets/secrets.yaml;
          sops.age.keyFile = "/tmp/test-age-key";
        };
        solaar = {config, ...}: let
          unit = config.systemd.user.services.solaar;
        in {
          imports = [self.modules.nixos.solaar];
          preferences.user.name = "operator";
          users.users.operator.isNormalUser = true;
          programs.solaar.enable = true;
          features.solaar.rules = "sample";
          assertions = [
            {
              assertion = unit.unitConfig.ConditionUser == "operator" && lib.any (lib.hasSuffix ":%E/solaar/rules.yaml") unit.serviceConfig.BindReadOnlyPaths;
              message = "Solaar rules must follow the configured user and stay scoped to the service.";
            }
          ];
        };
        vm-admin = {config, ...}: let
          inherit (config.virtualisation.incus) preseed;
          inherit (config.networking.firewall) interfaces;
          inherit (builtins.head preseed.profiles) devices;
          pool = builtins.head preseed.storage_pools;
        in {
          imports = [self.modules.nixos.vm];
          virtualisation.incus.enable = true;
          features.vm = {
            adminUser = "operator";
            bridgeName = "vmtest0";
            storagePool = "images";
          };
          users.users.operator.isNormalUser = true;
          assertions = [
            {
              assertion =
                devices.eth0.network
                == "vmtest0"
                && (builtins.head preseed.networks).name == devices.eth0.network
                && lib.elem 67 interfaces.${devices.eth0.network}.allowedUDPPorts
                && !(interfaces ? incusbr0)
                && devices.root.pool == "images"
                && pool.name == devices.root.pool
                && lib.hasSuffix "/${pool.name}" pool.config.source;
              message = "Incus must use the configured bridge and storage pool in the profile, network and firewall.";
            }
          ];
        };
        vm-disabled = {config, ...}: {
          imports = [self.modules.nixos.vm];
          virtualisation.incus.enable = false;
          features.vm.adminUser = "operator";
          assertions = [
            {
              assertion = !(config.users.users ? operator) && !(config.networking.firewall.interfaces ? incusbr0);
              message = "Disabling Incus should also disable its firewall and user changes.";
            }
          ];
        };
        deploy-rs-server = {
          imports = [self.nixosModules.deploy-rs-server];
          features.deploy-rs.server = {
            enable = true;
            user = "operator";
          };
          users.users.operator.isNormalUser = true;
        };
        deploy-rs-initiator = {
          imports = [self.nixosModules.deploy-rs-initiator];
          features.deploy-rs.initiator.enable = true;
        };
        display-mirror = {
          imports = [self.modules.nixos.display-mirror];
          features.display-mirror.enable = true;
        };
      };
    gui = evaluate self.nixosModules.browsec;
    guiEnabled = evaluate {
      imports = [self.nixosModules.browsec];
      users.users.operator.isNormalUser = true;
      programs.browsec.users = ["operator"];
    };
    alternate = pkgs.symlinkJoin {
      name = "alternate-browsec-gui";
      paths = [self.packages.${system}.browsec];
    };
    replaced =
      (guiEnabled.extendModules {
        modules = [{programs.browsec.package = alternate;}];
      }).config;
    unknown =
      (gui.extendModules {
        modules = [{programs.browsec.users = ["undeclared"];}];
      }).config;
    helper = guiEnabled.config.security.wrappers.browsec-browbox;
    browsecAccess = assert !(gui.config.security.wrappers ? browsec-browbox);
    assert !(gui.config.users.groups ? browsec-browbox) && !lib.elem gui.config.programs.browsec.package gui.config.environment.systemPackages;
    assert lib.any (check: !check.assertion && lib.hasPrefix "programs.browsec.users" check.message) unknown.assertions;
    assert helper.group == "browsec-browbox" && helper.permissions == "u=rx,g=x,o=";
    assert helper.owner == "root" && helper.capabilities == "cap_net_admin,cap_net_raw+ep" && !helper.setuid && !helper.setgid;
    assert lib.elem alternate replaced.environment.systemPackages && !lib.elem gui.config.programs.browsec.package replaced.environment.systemPackages;
    assert replaced.security.wrappers.browsec-browbox.source == "${alternate}/share/browsec/resources/xray/browbox-real";
    assert !(replaced.systemd.services ? browsec-headless) && !(replaced.environment.etc ? "browsec-desktop.json");
    assert guiEnabled.config.users.groups.browsec-browbox.members == ["operator"];
      builtins.seq guiEnabled.config.system.build.toplevel.drvPath (
        pkgs.runCommand "nixos-enabled-browsec" {} "touch $out"
      );
    hostsForSystem = lib.filterAttrs (_: host: host.pkgs.stdenv.hostPlatform.system == system) self.nixosConfigurations;
  in {
    checks = lib.mkMerge [
      (lib.mapAttrs hostEvaluationCheck hostsForSystem)
      (lib.mapAttrs' (name: module: {
          name = "nixos-module-${name}";
          value = evaluationCheck name module;
        })
        (lib.zipAttrs [leaves self.modules.nixos]))
      (lib.mapAttrs' (name: module: {
          name = "nixos-aggregate-${name}";
          value = evaluationCheck "aggregate-${name}" module;
        })
        aggregates)
      (lib.mapAttrs' (name: module: {
          name = "nixos-enabled-${name}";
          value = evaluationCheck "enabled-${name}" module;
        })
        enabledLeaves)
      {
        module-compatibility = import ./_module-compatibility.nix {inherit evaluate lib pkgs self;};
        nixos-inventory = inventory;
        nixos-module-composition = composition;
        nixos-enabled-browsec = browsecAccess;
      }
    ];
  };
}
