{pkgs}: let
  inherit (pkgs.lib) getExe;
  script = name: text: [
    (toString (pkgs.writeShellScript "desktop-${name}" ''
      set -eo pipefail
      ${text}
    ''))
  ];
  copy = "${pkgs.wl-clipboard}/bin/wl-copy";
  grim = getExe pkgs.grim;
in {
  screen = script "screen" "${grim} -l 0 - | ${copy}";
  annotate = script "annotate" "${pkgs.wl-clipboard}/bin/wl-paste | ${getExe pkgs.swappy} -f -";
  region = script "region" ''
    area=$(${getExe pkgs.slurp} -w 0) || exit 0
    ${grim} -g "$area" - | ${copy}
  '';
}
