{pkgs}: let
  ssid = "Nix-Guest";
  passphrase = "fixture-only";
  ap = (pkgs.formats.keyValue {}).generate "test-ap.conf" {
    inherit ssid;
    interface = "wlan0";
    driver = "nl80211";
    hw_mode = "g";
    channel = 6;
    wpa = 2;
    wpa_key_mgmt = "WPA-PSK";
    rsn_pairwise = "CCMP";
    wpa_passphrase = passphrase;
  };
  qml = pkgs.runCommand "wifi-quick-test" {} ''
    mkdir -p $out/Services
    cp ${../../../packages/quickshell/Services/Network.qml} $out/Services/Network.qml
    cp ${../../../packages/quickshell/Services/Nmcli.js} $out/Services/Nmcli.js
    cat > $out/shell.qml <<'QML'
    import Quickshell
    import QtQuick
    import qs.Services
    ShellRoot {
        Timer {
            running: true
            interval: 100
            onTriggered: Network.connect("${ssid}", "${passphrase}")
        }
        Timer {
            running: true
            interval: 2500
            repeat: true
            onTriggered: {
                if (Network.connecting)
                    return;
                Network.refresh();
                if (Network.lastError) {
                    console.log("Connection failed");
                    Qt.quit();
                } else if (Network.ssid === "${ssid}") {
                    console.log("Joined guest");
                    Qt.quit();
                }
            }
        }
    }
    QML
  '';
in
  pkgs.testers.runNixOSTest {
    name = "quickshell-wifi";
    qemu.forceAccel = true;
    nodes.machine = {
      lib,
      pkgs,
      ...
    }: {
      boot.kernelModules = ["mac80211_hwsim"];
      systemd.services.iwd.serviceConfig.ExecStart = lib.mkForce ["" "${pkgs.iwd}/libexec/iwd -i wlan1"];
      networking = {
        useNetworkd = lib.mkForce false;
        usePredictableInterfaceNames = false;
        networkmanager = {
          enable = true;
          wifi.backend = "iwd";
          unmanaged = ["interface-name:wlan0" "interface-name:eth*"];
        };
        useDHCP = false;
        firewall.enable = false;
      };
      environment.systemPackages = [pkgs.dnsmasq];
      virtualisation.memorySize = 1152;
    };
    testScript = ''
      from datetime import timedelta
      deadline = timedelta(seconds=75)
      machine.start()
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_unit("NetworkManager.service")
      machine.wait_for_unit("iwd.service")
      machine.wait_until_succeeds("ip link show wlan0 && ip link show wlan1", timeout=deadline)
      machine.succeed("${pkgs.hostapd}/bin/hostapd -B ${ap}")
      machine.succeed("ip address add 192.168.77.1/24 dev wlan0")
      machine.succeed("dnsmasq -p 0 -i wlan0 -F 192.168.77.20,192.168.77.30,1h")
      machine.wait_until_succeeds("nmcli device wifi list --rescan yes | grep -F ${ssid}", timeout=deadline)
      output = machine.succeed(
          "install -d -m700 /tmp/run && XDG_RUNTIME_DIR=/tmp/run QT_QPA_PLATFORM=offscreen "
          "QT_QUICK_BACKEND=software timeout 45 dbus-run-session -- ${pkgs.quickshell}/bin/quickshell -p ${qml} 2>&1",
          timeout=deadline
      )
      assert "${passphrase}" not in output and "Joined guest" in output
      machine.succeed("ip -br -4 addr show wlan1 | grep -F 192.168.77.")
    '';
  }
