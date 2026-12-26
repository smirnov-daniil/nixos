{self, ...}: {
  flake.openwrtModules.slade-configuration = {lib, ...}: let
    lan = import ../../lib/lan-plan.nix {inherit lib;} (import ../../profiles/home-lan.nix);
    taiLung = self.nixosConfigurations.tai-lung.config;
    inherit (taiLung) sanctum;
    inherit (sanctum.nginx) sshOverTls;
    accessible = lib.filter (service:
      service.enable && (service.allowedNetworks == [] || lib.elem lan.cidr service.allowedNetworks) && builtins.hasAttr service.domain taiLung.services.nginx.virtualHosts)
    (builtins.attrValues sanctum.services);
    domains = [sanctum.domain] ++ lib.optional sshOverTls.enable sshOverTls.domain ++ map (service: service.domain) accessible;
  in {
    networking = {
      inherit lan;
      hostName = lan.hostname;
      wan = "dhcp";
    };
    firmware = {
      packages = ["dnsmasq" "dropbear" "firewall4" "luci" "ucert"];
      publicKey = ../../packages/rd05/slade/firmware.pub;
      configHash = "7665d5377e6bd076f59325d0dbfc53253925c054b8564e2c75c4a2bd6c9d0072";
    };
    features = {
      wifi = {
        ssid = "WiFi";
        country = "RU";
        channel2g = 6;
        channel5g = 36;
        passwordSecret = "wifi_psk";
      };
      dhcp.leaseHours = lan.leaseHours;
      dns = {
        domain = "lan";
        overrides = lib.mkIf sanctum.nginx.enable (lib.genAttrs domains (_: "tai-lung"));
      };
      firewall = {
        wanPolicy = "DROP";
        forwards.tai-lung.tcp = [80 443];
      };
      ssh = {
        authorizedKey = ../../packages/rd05/slade/admin.pub;
        passwordAuthentication = false;
      };
    };
  };
}
