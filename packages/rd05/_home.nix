{
  wan,
  dropWan ? false,
  domain ? "lan",
  subnet,
  dhcpStart,
  dhcpLimit,
  leaseHours,
  country,
  wifi5,
  wifi2,
}: let
  base = import ./_network.nix {inherit subnet dhcpStart dhcpLimit leaseHours dropWan domain;};
  radio = index: band: htmode: channels: {
    ssid,
    channel,
  }:
    assert builtins.isString ssid && builtins.match "[A-Za-z0-9._ -]{1,32}" ssid != null && builtins.match " +" ssid == null;
    assert builtins.elem channel channels; ''
      config wifi-device 'radio${index}'
        option type 'mac80211'
        option phy 'phy${index}'
        option serialize '1'
        option band '${band}'
        option channel '${toString channel}'
        option country '${country}'
        option htmode '${htmode}'
        option disabled '1'

      config wifi-iface 'default_radio${index}'
        option device 'radio${index}'
        option ifname 'wlan${index}'
        option mode 'ap'
        option network 'lan'
        option ssid '${ssid}'
        option encryption 'psk2+ccmp'
        option disabled '1'
    '';
in
  assert wan == "dhcp";
  assert builtins.isString country && builtins.match "[A-Z]{2}" country != null;
    base
    // {
      wireless = radio "0" "5g" "VHT80" [36 40 44 48] wifi5 + "\n" + radio "1" "2g" "HT20" [1 6 11] wifi2;
    }
