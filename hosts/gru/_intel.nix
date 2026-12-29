lib: let
  bus = 0;
  device = 2;
  function = 0;
  hex = n: lib.fixedWidthString 2 "0" (lib.toLower (lib.toHexString n));
in {
  busId = "PCI:${toString bus}:${toString device}:${toString function}";
  render = "/dev/dri/by-path/pci-0000:${hex bus}:${hex device}.${toString function}-render";
}
