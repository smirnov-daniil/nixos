{lib}:
import ./_lan-plan.nix {inherit lib;} {
  hostname = "slade";
  subnet = 31;
  dhcpStart = 6;
  dhcpLimit = 249;
  leaseHours = 12;
  spare = 5;
  hosts = {
    tai-lung = {
      address = 2;
      mac = "4c:cc:6a:7e:63:d0";
      broadcast = true;
    };
    gru = {
      address = 3;
      mac = "84:7b:57:f4:21:94";
    };
    vilgax = {
      address = 4;
      mac = "fc:34:97:a4:40:cc";
    };
  };
}
