{...}: {
  flake.openwrtModules.slade-hardware = {
    hardware = {
      target = "realtek";
      subtarget = "rtl8197f";
      device = "xiaomi_r4_rd05";
    };
  };
}
