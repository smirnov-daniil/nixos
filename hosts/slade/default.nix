{
  firmware = {
    configHash = "7665d5377e6bd076f59325d0dbfc53253925c054b8564e2c75c4a2bd6c9d0072";
  };
  features = {
    sanctum = {
      host = "tai-lung";
      dns = true;
      forwardWeb = true;
    };
    wifi = {
      ssid = "WiFi";
      country = "RU";
      channel2g = 6;
      channel5g = 36;
      passwordSecret = "wifi_psk";
    };
    dns.domain = "lan";
    ssh.passwordAuthentication = false;
  };
}
