{
  dropWan ? false,
  domain ? "lan",
  subnet ? 31,
  dhcpStart ? 100,
  dhcpLimit ? 150,
  leaseHours ? 12,
}: let
  wanPolicy =
    if dropWan
    then "DROP"
    else "REJECT";
  inRange = min: max: n:
    builtins.isInt n && n >= min && n <= max;
  radio = index: band: ''
    config wifi-device 'radio${index}'
      option type 'mac80211'
      option phy 'phy${index}'
      option band '${band}'
      option disabled '1'
  '';
in
  assert inRange 0 255 subnet;
  assert inRange 2 254 dhcpStart;
  assert inRange 1 (255 - dhcpStart) dhcpLimit;
  assert inRange 1 168 leaseHours; {
    network = ''
      config interface 'loopback'
        option device 'lo'
        option proto 'static'
        option ipaddr '127.0.0.1'
        option netmask '255.0.0.0'

      config device 'br_lan'
        option name 'br-lan'
        option type 'bridge'
        list ports 'eth1'

      config interface 'lan'
        option device 'br-lan'
        option proto 'static'
        option ipaddr '192.168.${toString subnet}.1'
        option netmask '255.255.255.0'

      config interface 'wan'
        option device 'eth2'
        option proto 'dhcp'
    '';
    dhcp = ''
      config dnsmasq 'resolver'
        option domainneeded '1'
        option boguspriv '1'
        option rebind_protection '1'
        option localservice '1'
        option domain '${domain}'
        option local '/${domain}/'
        option leasefile '/tmp/dhcp.leases'
        option resolvfile '/tmp/resolv.conf.d/resolv.conf.auto'

      config dhcp 'lan'
        option interface 'lan'
        option start '${toString dhcpStart}'
        option limit '${toString dhcpLimit}'
        option leasetime '${toString leaseHours}h'
        option dhcpv4 'server'

      config dhcp 'wan'
        option interface 'wan'
        option ignore '1'
    '';
    firewall = ''
      config defaults 'policy'
        option input 'REJECT'
        option output 'ACCEPT'
        option forward '${wanPolicy}'
        option synflood_protect '1'

      config zone 'inside'
        option name 'lan'
        list network 'lan'
        option input 'ACCEPT'
        option output 'ACCEPT'
        option forward 'ACCEPT'

      config zone 'outside'
        option name 'wan'
        list network 'wan'
        option input '${wanPolicy}'
        option output 'ACCEPT'
        option forward '${wanPolicy}'
        option masq '1'
        option mtu_fix '1'

      config forwarding 'internet'
        option src 'lan'
        option dest 'wan'

      config rule 'renew'
        option name 'Allow-DHCP-Renew'
        option src 'wan'
        option proto 'udp'
        option src_port '67'
        option dest_port '68'
        option target 'ACCEPT'
        option family 'ipv4'
    '';
    wireless = radio "0" "5g" + "\n" + radio "1" "2g";
  }
