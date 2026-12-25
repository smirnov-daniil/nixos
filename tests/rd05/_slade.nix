{
  pkgs,
  profile,
  lan,
}: let
  path = pkgs.lib.makeBinPath [pkgs.uci pkgs.shadow pkgs.coreutils pkgs.gnugrep pkgs.gnused pkgs.gawk pkgs.busybox];
in
  pkgs.writeShellScriptBin "slade-deploy-test" ''
    exec ${pkgs.bubblewrap}/bin/bwrap --unshare-all --die-with-parent --new-session --clearenv \
      --uid 0 --gid 0 --cap-add CAP_SYS_CHROOT --setenv PATH ${path} --ro-bind /nix/store /nix/store \
      --proc /proc --dev /dev --tmpfs /tmp --tmpfs /etc --tmpfs /sys \
      --ro-bind ${profile} /rom --ro-bind ${lan} /rd05-home-lan \
      --ro-bind ${../../packages/rd05/slade/deploy.py} /project/packages/rd05/slade/deploy.py \
      --ro-bind ${../../packages/rd05/slade/apply.sh} /project/packages/rd05/slade/apply.sh \
      --chdir /tmp ${pkgs.python3}/bin/python3 -I ${./slade.py}
  ''
