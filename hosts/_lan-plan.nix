{lib}: {
  hostname,
  subnet,
  dhcpStart,
  dhcpLimit,
  leaseHours,
  spare,
  hosts,
}: let
  ip = address: "192.168.${toString subnet}.${toString address}";
  inRange = min: max: n: builtins.isInt n && n >= min && n <= max;
  normalize = name: {
    address,
    mac,
    broadcast ? false,
  }: let
    normalized = lib.toLower mac;
  in
    assert builtins.match "[a-z]([a-z0-9-]{0,61}[a-z0-9])?" name != null;
    assert builtins.match "[0-9a-f][02468ace](:[0-9a-f]{2}){5}" normalized != null && normalized != "00:00:00:00:00:00";
    assert builtins.isBool broadcast; {
      inherit address broadcast;
      mac = normalized;
      ip = ip address;
    };
  devices = builtins.mapAttrs normalize hosts;
  values = builtins.attrValues devices;
  addresses = [spare] ++ map (h: h.address) values;
in
  assert builtins.match "[a-z]([a-z0-9-]{0,61}[a-z0-9])?" hostname != null && !(builtins.hasAttr hostname hosts);
  assert inRange 0 255 subnet;
  assert inRange 2 254 dhcpStart && inRange 1 (255 - dhcpStart) dhcpLimit;
  assert inRange 1 168 leaseHours;
  assert lib.allUnique addresses && lib.allUnique (map (h: h.mac) values);
  assert builtins.all (n: inRange 2 254 n && !(inRange dhcpStart (dhcpStart + dhcpLimit - 1) n)) addresses; {
    inherit hostname subnet dhcpStart dhcpLimit leaseHours;
    gateway = ip 1;
    cidr = "${ip 0}/24";
    spare = ip spare;
    hosts = devices;
  }
