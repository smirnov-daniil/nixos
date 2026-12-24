let
  source = "1847507b53694e7d8c80754f234622d4384f56d4";
  raw = "https://raw.githubusercontent.com/Et3rix";
  file = root: path: sha256: {
    url = "${root}/${path}";
    inherit sha256;
  };
  src = file "${raw}/OpenWRT_RD05_Source/${source}";
  base = "890a15058a4824d55d9cbc8b75c732c1b0ef80a2";
in {
  inherit source;
  files = {
    "overlay.tar.gz" = file "https://codeload.github.com/Et3rix/OpenWRT_RD05_Source/tar.gz" source "1c4a157da48aea2ee0844b5b12f3d001aaca8cf2d1ec74e176ffe68ba42d929e";
    "full.tar.gz" = file "https://codeload.github.com/tobyw121/Openwrt_RTL/tar.gz" base "40662c0fee788572659396399a51d1670e5a581c7feeed02484d89cbda4498d4";
    "rd05.patch" = src "patches/rd05-over-upstream-890a150.patch" "515aeb7858d807a056f494f672c04076c90293098e643794dafcd028beeb3d15";
    "rd05.diffconfig" = src "configs/rd05.diffconfig" "e2108384f64d3722681eda910769f5903c3f57d337559384fd49f64c05414240";
    "rd05.dts" = src "target/linux/realtek/dts/rtl8197f_xiaomi_r4-rd05.dts" "034d9bc8adb0ecd8da86ba35d61a5bc07267d690481cdb8695d2398a4736c6c9";
    "rtl8197f.mk" = src "target/linux/realtek/image/rtl8197f.mk" "1a5a11978894986f74f0016149e7d1531dd24ec598deaf1ebec984d05e8ac83e";
  };
}
