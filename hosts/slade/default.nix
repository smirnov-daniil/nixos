{
  platform = "openwrt";
  profiles = [];
  modules = ["home-lan" "sanctum-dns"];
  local = {
    dnsHost = "tai-lung";
    firmwareKey = "firmware";
    adminKey = "admin";
  };
  settings = {
    networking.wan = "dhcp";
    firmware = {
      packages = ["dnsmasq" "dropbear" "firewall4" "luci" "ucert"];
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
      dns.domain = "lan";
      firewall = {
        wanPolicy = "DROP";
        forwards.tai-lung.tcp = [80 443];
      };
      ssh.passwordAuthentication = false;
    };
  };
}
