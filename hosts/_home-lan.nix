{lib}:
import ./_lan-plan.nix {inherit lib;} {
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
      mac = "a0:36:bc:6b:87:33";
    };
    vilgax = {
      address = 4;
      mac = "fc:34:97:a4:40:cc";
    };
  };
}
