{lib}: let
  octet = "(0|[1-9][0-9]?|1[0-9]{2}|2[0-4][0-9]|25[0-5])";
  address = "${octet}[.]${octet}[.]${octet}[.]${octet}";
  label = "[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?";
  numeric = name: lib.all (part: builtins.match "([0-9]+|0[xX][[:xdigit:]]+)" part != null) (lib.splitString "." name);
  binary = width: number: lib.fixedWidthString width "0" (lib.concatMapStrings toString (lib.toBaseDigits 2 number));
  bytes = lib.concatMapStrings (value: binary 8 (lib.toInt value));
  network = bits: value: builtins.match "0*" (builtins.substring bits (builtins.stringLength value) value) != null;
  block = bits: start: builtins.substring 0 bits (lib.concatMapStrings (binary 8) start);
  private = [(block 8 [10]) (block 10 [100 64]) (block 12 [172 16]) (block 16 [192 168])];
  ipv4 = endpoint: value: let
    parts = builtins.match "${address}/([1-9]|[12][0-9]|3[0-2])" value;
    bits = lib.toInt (lib.last parts);
    base = bytes (lib.take 4 parts);
    prefix = builtins.substring 0 bits base;
    node = builtins.match address endpoint;
  in
    parts
    != null
    && network bits base
    && lib.any (range: lib.hasPrefix range prefix) private
    && (
      if numeric endpoint
      then node != null && lib.hasPrefix prefix (bytes node)
      else builtins.stringLength endpoint <= 253 && builtins.match "${label}([.]${label})*" endpoint != null
    );
  ipv6 = value: let
    parsed = lib.network.ipv6.fromString value;
    base = lib.concatMapStrings (part: binary 16 (lib.fromHexString part)) (lib.splitString ":" parsed.address);
  in
    builtins.match "[Ff][CcDd][0-9a-fA-F]{2}:[0-9a-fA-F:]*/[1-9][0-9]*" value
    != null
    && parsed.prefixLength >= 7
    && network parsed.prefixLength base;
in
  endpoint: prefixes:
    builtins.length prefixes == 2 && ipv4 endpoint (builtins.head prefixes) && ipv6 (lib.last prefixes)
