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
    wireguard = interfaces: config:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.modules.nixos.wireguard
          {
            boot.isContainer = true;
            system.stateVersion = "25.11";
            sops.defaultSopsFile = ../hosts/gru/secrets/secrets.yaml;
            sops.age.keyFile = "/tmp/test-age-key";
            features.wireguard = {inherit interfaces;};
          }
          config
        ];
      }).config;
    wslNode = extra:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.modules.nixos.wsl
          self.modules.nixos.net
          {
            features.net.enable = true;
            system.stateVersion = "25.11";
            networking.hostName = "work";
            preferences.user.name = lib.mkDefault "operator";
            wsl.enable = true;
            access.wheel = true;
          }
          extra
        ];
      }).config;
    windowsDns = wslNode {networking.nameservers = [];};
    alternate = wslNode {
      preferences.user.name = "alice";
      users.users.alice = {
        uid = 1024;
        group = "staff";
      };
      users.groups.staff.gid = 2108;
    };
    custom = wslNode {
      users.users.operator = {
        uid = 1023;
        group = "work";
      };
      users.groups.work.gid = 2107;
      networking = {
        networkmanager = {
          enable = true;
          wifi.backend = "wpa_supplicant";
          plugins = [];
        };
        nameservers = ["192.0.2.1"];
      };
    };
    integration = cfg: let
      inherit (cfg) fileSystems wsl;
      inherit (wsl.wslConf) automount;
      managed = ["${automount.root}/wsl" "${automount.root}/wslg" "/usr/lib/wsl" "/tmp/.X11-unix"];
      duplicates = mount: lib.any (prefix: mount == prefix || lib.hasPrefix "${prefix}/" mount) managed;
    in
      assert wsl.wslConf.user.default == cfg.users.users.${wsl.defaultUser}.name;
      assert wsl.wslConf.network.hostname == cfg.networking.hostName && cfg.networking.hostName == cfg.preferences.hostname;
      assert !lib.any duplicates (builtins.attrNames fileSystems);
      assert !automount.enabled || !lib.any (fs: fs.fsType == "9p" && builtins.match "[A-Za-z]:.*" fs.device != null) (builtins.attrValues fileSystems);
        builtins.seq cfg.system.build.toplevel.drvPath true;
    access = cfg: let
      user = cfg.wsl.defaultUser;
      member = group: cfg.users.users.${user}.group == group || lib.elem user (cfg.users.groups.${group}.members or []);
    in
      user
      == cfg.preferences.user.name
      && member "wheel"
      && member "networkmanager" == cfg.networking.networkmanager.enable
      && (!cfg.access.incusAdmin || cfg.features.vm.adminUser == user)
      && member "incus-admin" == (cfg.virtualisation.incus.enable && cfg.features.vm.adminUser == user)
      && (!cfg.features.wsl-no-wifi.enable || wifiDisabled cfg);
    lich = self.nixosConfigurations.lich.config;
    workspace = lich.fileSystems."/workspace";
    devices = [lich.fileSystems."/".device lich.fileSystems."/mnt/z".device] ++ map (swap: swap.device) lich.swapDevices;
    wifiDisabled = config:
      lib.elem "type:wifi" config.networking.networkmanager.unmanaged
      && !config.networking.wireless.enable
      && !config.networking.wireless.iwd.enable;
    noWifi = wslNode {
      imports = [self.modules.nixos.wsl-no-wifi];
      features.wsl-no-wifi.enable = true;
      networking.networkmanager.enable = true;
      networking.wireless = {
        enable = true;
        iwd.enable = true;
      };
    };
    shared.envSecret = "wireguard/wg0-env";
    sample = {
      vpn-1 = shared;
      "vpn.2" = shared;
    };
    cfg = wireguard sample {};
    profiles = cfg.networking.networkmanager.ensureProfiles;
    invalid = definitions: overrides: let
      c = wireguard definitions overrides;
    in
      lib.any (check: !check.assertion && lib.hasInfix "wireguard" (lib.toLower check.message)) c.assertions;
    validate = pkgs.writeShellScript "validate-wireguard" cfg.systemd.services.NetworkManager-ensure-profiles.preStart;
    keys = map (s: "VPN_1_${s}") ["PRIVATE_KEY" "MTU" "DNS" "ADDRESS" "PEER_PUBLIC_KEY" "PEER_ENDPOINT" "PEER_ALLOWED_IPS" "PEER_KEEPALIVE"];
  in {
    checks.wsl-network = assert integration windowsDns && integration custom;
    assert integration noWifi && wifiDisabled noWifi;
    assert lich.wsl.enable && !lich.virtualisation.incus.enable;
    assert lich.networking.networkmanager.enable && wifiDisabled lich;
    assert lich.swapDevices != [] && lib.allUnique devices && lib.all (device: builtins.match "/dev/disk/by-uuid/[^/]+" device != null) devices;
    assert lich.fileSystems."/mnt/z".fsType == "ext4" && workspace.device == "/mnt/z/workspace";
    assert workspace.fsType == "none" && lib.elem "bind" workspace.options && lib.elem "/mnt/z" workspace.depends;
    assert integration alternate && alternate.wsl.wslConf.automount.options == "metadata,uid=1024,gid=2108";
    assert windowsDns.wsl.wslConf.network.generateResolvConf;
    assert custom.wsl.defaultUser == "operator" && custom.wsl.wslConf.automount.options == "metadata,uid=1023,gid=2107";
    assert !custom.wsl.wslConf.network.generateResolvConf && custom.networking.nameservers == ["192.0.2.1"];
    assert !custom.networking.wireless.iwd.enable && custom.networking.networkmanager.plugins == [];
    assert lib.all (node: !node.config.wsl.enable || (integration node.config && access node.config)) (lib.filter (node: node.config ? wsl && node.pkgs.stdenv.hostPlatform.system == system) (builtins.attrValues self.nixosConfigurations));
      pkgs.runCommand "wsl-network" {} "touch $out";
    checks.nixos-enabled-wireguard = assert cfg.networking.networkmanager.enable;
    assert profiles.profiles.vpn-1.wireguard.private-key == "$VPN_1_PRIVATE_KEY";
    assert profiles.profiles."vpn.2".ipv4.address1 == "$VPN_2_ADDRESS";
    assert profiles.environmentFiles == [cfg.sops.secrets.${shared.envSecret}.path];
    assert invalid (sample // {"VPN.1" = shared;}) {};
    assert invalid (sample // {vpn3 = shared // {id = "vpn-1";};}) {};
    assert invalid {"bad/interface" = shared;} {};
    assert invalid sample {networking.networkmanager.enable = false;};
      builtins.seq cfg.system.build.toplevel.drvPath (
        pkgs.runCommand "nixos-enabled-wireguard" {} ''
          for first in ${lib.concatStringsSep " " keys}; do
            export "$first=sample" "''${first/1/2}=sample"
          done
          ${validate}
          unset VPN_2_PEER_ENDPOINT
          if ${validate} 2>error; then exit 1; fi
          [[ $(<error) = *VPN_2_PEER_ENDPOINT* ]]
          touch "$out"
        ''
      );
  };
}
