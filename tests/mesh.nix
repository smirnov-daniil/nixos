{
  self,
  inputs,
  ...
}: {
  perSystem = {
    lib,
    pkgs,
    ...
  }: let
    inherit (self.nixosModules) mesh;
    tai-lung = import ./_tai-lung-fixture.nix {inherit self lib;};
    inherit (import ./_gru.nix {inherit lib self inputs;}) data variant;
    actual = self.nixosConfigurations.gru;
    gru = variant {
      services.tailscale = {
        enable = true;
        useRoutingFeatures = "client";
      };
      features.wireguard.interfaces.wg0.envSecret = "wireguard/wg0-env";
    };
    isTailnet = link: name: link.privateHttps != null && removeAttrs link ["privateHttps"] == tailnet name;
    tailnet = name: {
      interface = "tailscale0";
      prefixes = ["100.64.0.0/10" "fd7a:115c:a1e0::/48"];
      endpoint = name;
      directIPv4Probe = "tailscale-ping";
    };
    alternate = {
      interface = "private-test";
      prefixes = ["10.17.0.0/16" "fd43:1::/48"];
      endpoint = "peer.example.test";
      directIPv4Probe = null;
      privateHttps = null;
    };
    provider = link: {
      imports = [mesh];
      features.mesh = {inherit link;};
    };
    replace = host: modules:
      (host.extendModules {
        modules = [{services.tailscale.enable = lib.mkForce false;}] ++ modules;
      }).config;
    portOnly = (gru.extendModules {modules = [{services.tailscale.openFirewall = true;}];}).config;
    other = replace tai-lung [
      (provider (lib.mkDefault (alternate
        // {
          privateHttps = {
            port,
            url,
            unit,
            ...
          }: {
            wantedBy = ["multi-user.target"];
            after = [unit];
            serviceConfig.ExecStart = "${pkgs.coreutils}/bin/true ${toString port} ${url}";
          };
        })))
    ];
    untrusted = replace gru [(provider alternate)];
    off = replace gru [mesh {features.mesh.trustInterface = true;}];
    wg = cfg:
      cfg.networking.networkmanager.ensureProfiles.profiles ? wg0
      && !lib.elem "wg0" cfg.networking.firewall.trustedInterfaces;
    noTailnet = cfg:
      !cfg.services.tailscale.enable
      && !(cfg.systemd.services ? tailscaled)
      && !lib.elem "tailscale0" cfg.networking.firewall.trustedInterfaces
      && !lib.elem cfg.services.tailscale.port cfg.networking.firewall.allowedUDPPorts;
    accepts = modules: let
      cfg =
        (lib.evalModules {
          modules = [mesh {options.networking.firewall.trustedInterfaces = lib.mkOption {type = lib.types.listOf lib.types.str;};}] ++ modules;
        }).config;
    in
      (builtins.tryEval (builtins.deepSeq cfg.features.mesh.link true)).success;
    rejects = link: !(accepts [(provider link)]);
    trusted = cfg: cfg.networking.firewall.trustedInterfaces;
    clientFirewall = cfg: let
      tailscale = cfg.services.tailscale;
    in
      trusted cfg
      == ["lo"]
      && !tailscale.openFirewall
      && !lib.elem tailscale.port cfg.networking.firewall.allowedUDPPorts;
    host = gru.config;
    server = tai-lung.config;
    declared = import ../hosts/tai-lung;
    node = self.nixosConfigurations.tai-lung;
    live = node.config;
    inherit (live.features.mesh) link trustInterface;
    inherit (live.services) tailscale;
    declaredLink = declared.features.mesh.link or null;
    selected =
      if declaredLink != null
      then link != null && lib.matchAttrs declaredLink link
      else if declared ? features.mesh.link
      then link == null
      else if tailscale.enable && node.options.features.mesh.link.highestPrio >= (lib.mkDefault null).priority
      then link != null && isTailnet link live.networking.hostName
      else !tailscale.enable || link != null;
  in {
    checks.nixos-enabled-mesh = assert actual.config.services.tailscale.enable == (data.services.tailscale.enable or false);
    assert isTailnet host.features.mesh.link "gru" && wg host;
    assert host.services.tailscale.useRoutingFeatures == "client";
    assert clientFirewall host && clientFirewall actual.config;
    assert isTailnet portOnly.features.mesh.link "gru" && trusted portOnly == ["lo"];
    assert lib.elem portOnly.services.tailscale.port portOnly.networking.firewall.allowedUDPPorts;
    assert tailscale.enable == (declared.services.tailscale.enable or false);
    assert selected;
    assert trustInterface == (declared.features.mesh.trustInterface or false);
    assert !tailscale.enable || tailscale.openFirewall == (declared.services.tailscale.openFirewall or false);
    assert trusted live == lib.optional (link != null && trustInterface) link.interface ++ ["lo"];
    assert lib.elem tailscale.port live.networking.firewall.allowedUDPPorts == (tailscale.enable && tailscale.openFirewall);
    assert !tailscale.enable || (tailscale.useRoutingFeatures == "none" && tailscale.extraSetFlags == ["--ssh=false" "--accept-dns=false"]);
    assert isTailnet server.features.mesh.link "tai-lung";
    assert server.services.tailscale.useRoutingFeatures == "none" && server.services.tailscale.openFirewall;
    assert trusted server == ["tailscale0" "lo"] && lib.elem server.services.tailscale.port server.networking.firewall.allowedUDPPorts;
    assert noTailnet off && off.features.mesh.link == null && wg off && trusted off == ["lo"];
    assert noTailnet untrusted && untrusted.features.mesh.link == alternate && wg untrusted && trusted untrusted == ["lo"];
    assert noTailnet other && removeAttrs other.features.mesh.link ["privateHttps"] == removeAttrs alternate ["privateHttps"] && trusted other == [alternate.interface "lo"];
    assert other.systemd.services.pecunia-https.serviceConfig.ExecStart == "${pkgs.coreutils}/bin/true 9444 http://127.0.0.1:5018";
    assert lib.elem "pecunia-api.service" other.systemd.services.pecunia-https.after;
    assert accepts [(provider alternate)];
    assert accepts [(provider (alternate // {endpoint = "10.17.0.2";}))];
    assert accepts [(provider ((tailnet "100.127.255.254") // {interface = "tun3";}))];
    assert rejects (tailnet "100.128.0.1");
    assert !(accepts [(provider alternate) (provider (tailnet "old"))]);
    assert lib.all (key: rejects (removeAttrs alternate [key])) ["interface" "prefixes" "endpoint"];
    assert accepts [(provider (removeAttrs alternate ["directIPv4Probe"]))];
    assert rejects (alternate // {directIPv4Probe = "unknown";});
    assert lib.all (interface: rejects (alternate // {inherit interface;})) ["" "lo" "tun*" "userspace-networking"];
    assert lib.all (endpoint: rejects (alternate // {inherit endpoint;})) ["" "-oProxy" "host name" "peer..example" "10.0.0.300" "0.0.0.0" "127.0.0.1" "8.8.8.8" "10.18.0.1"];
    assert lib.all (endpoint: rejects (alternate // {inherit endpoint;})) [
      "0x7f000001"
      "0X7F.0.0.1"
      "0x7f.0x0.0x0.0x1"
      "10.17.0.0x01"
      "0177.1"
      "2130706433"
    ];
    assert accepts [(provider (alternate // {endpoint = "0x7f.example.test";}))];
    assert lib.all (prefixes: rejects (alternate // {inherit prefixes;})) [
      []
      ["10.17.0.0/16"]
      ["10.17.0.0/16" "10.18.0.0/16"]
      ["10.17.0.0/16" "::/0"]
      ["0.0.0.0/0" "fd43:1::/48"]
      ["10.0.0.0/7" "fd43:1::/48"]
      ["10.0.0.300/16" "fd43:1::/48"]
      ["10.17.0.0/16" "fd43:1::/129"]
      ["10.17.0.1/16" "fd43:1::/48"]
      ["10.17.0.0/16" "fd43:1::1/48"]
    ];
      builtins.deepSeq (map (cfg: cfg.system.build.toplevel.drvPath) [off untrusted other]) (
        pkgs.runCommand "nixos-enabled-mesh" {} "touch $out"
      );
  };
}
