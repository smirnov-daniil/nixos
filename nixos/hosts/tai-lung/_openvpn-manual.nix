{
  services.openvpn.servers.somevpn = {
    config = "config /root/nixos/openvpn/be.ovpn";
    autoStart = false;
  };
}
