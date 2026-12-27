{
  inputs,
  lib,
  self,
  ...
}: let
  sources = import ../tools/_sources.nix;
  directory = name: ./. + "/${name}";
  regular = name: file: (builtins.readDir (directory name)).${file} or null == "regular";
  hardware = name:
    assert lib.assertMsg (regular name "hardware.nix") "Missing hardware.nix for ${name}";
      import (directory name + "/hardware.nix");
  class = name: let
    module = hardware name;
    value =
      if builtins.isFunction module
      then "nixos"
      else module._class or "nixos";
  in
    assert lib.assertMsg (lib.elem value ["nixos" "openwrt"]) "Unknown hardware class for ${name}"; value;
  hosts = lib.groupBy class (sources.hostNames ../.);
  machines = hosts.nixos or [];
  routers = hosts.openwrt or [];
  data = name: let
    path = directory name + "/default.nix";
  in {
    _file = toString path;
    config = import path;
  };
  configuration = name: let
    path = directory name + "/configuration.nix";
  in
    if regular name "configuration.nix"
    then import path {inherit inputs lib self;} {directory = directory name;}
    else data name;
  exports = name: {
    "${name}-hardware".imports =
      [(hardware name)]
      ++ lib.optionals (regular name "_disko.nix") [
        inputs.disko.nixosModules.disko
        (directory name + "/_disko.nix")
      ];
    "${name}-configuration".imports =
      [
        {networking.hostName = name;}
        (configuration name)
      ]
      ++ lib.attrValues (self.modules.nixos or {});
    ${name}.imports = [
      self.nixosModules."${name}-configuration"
      self.nixosModules."${name}-hardware"
    ];
  };
  router = name: {
    "${name}-hardware" = hardware name;
    "${name}-configuration" =
      if regular name "configuration.nix"
      then
        import (directory name + "/configuration.nix") {
          inherit lib;
          inherit (self) nixosConfigurations;
        } (import (directory name))
      else data name;
  };
  nodes = lib.filter (name: regular name "_node.nix") machines;
  names = lib.concatMap (name: builtins.attrNames (exports name)) machines;
in {
  flake = {options, ...}: let
    public = lib.concatMap (def: builtins.attrNames def.value) options.nixosModules.definitionsWithLocations;
  in {
    nixosModules = assert lib.assertMsg (lib.allUnique names) "Duplicate host module name";
      lib.mergeAttrsList (map exports machines);
    nixosConfigurations = assert lib.assertMsg (lib.allUnique public) "Duplicate public NixOS module name";
      lib.genAttrs machines (name:
        inputs.nixpkgs.lib.nixosSystem {
          modules = [self.nixosModules.${name}];
        });
    openwrtModules = lib.mergeAttrsList (map router routers);
    openwrtConfigurations = lib.genAttrs routers (name: let
      result = import ../openwrt {
        inherit lib;
        modules = [self.openwrtModules."${name}-hardware" self.openwrtModules."${name}-configuration"];
      };
    in
      assert lib.assertMsg (result.plan.hostname == name) "OpenWrt LAN hostname differs from directory ${name}"; result);
    deploy.nodes = lib.filterAttrs (_: node: node != null) (lib.genAttrs nodes (name:
      import (directory name + "/_node.nix") {
        inherit inputs;
        node = self.nixosConfigurations.${name};
      }));
  };
}
