{...}: {
  flake.openwrtModules.slade-configuration = {lib, ...}: let
    lan = import ../_home-lan.nix {inherit lib;};
  in {
    networking = {
      inherit lan;
      hostName = lan.hostname;
      wan = "dhcp";
    };
    firmware = {
      packages = ["dnsmasq" "dropbear" "firewall4" "luci" "ucert"];
      publicKey = ../../packages/rd05/slade/firmware.pub;
      configHash = "d5ced88ba6b330dc8380e437a1208d418fdee63900204983c1929bbe3787b4ed";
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
      dns.domain = "lan";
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
