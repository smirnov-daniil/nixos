{
  extend,
  lib,
}: let
  disabled = {sanctum.media.browsec.enable = lib.mkForce false;};
  direct = extend disabled;
  provider = {
    proxy = "socks5://127.0.0.1:11080";
    probeProxy = "socks5h://127.0.0.1:11080";
    guard = "test-guard";
    tunnel = "test-tunnel";
    directNetworks = ["192.0.2.0/24"];
  };
  alternate = extend {
    imports = [disabled];
    sanctum.media.bypass.provider = provider;
    systemd.services = {
      test-guard.script = "true";
      test-tunnel.script = "true";
    };
  };
  clean = c:
    !(c.sops.secrets ? "browsec/credentials")
    && !(c.users.groups ? browsec-operators)
    && !(c.sanctum.tcpPorts ? browsec)
    && !(lib.any (lib.hasPrefix "browsec-") (builtins.attrNames c.systemd.services));
  units = alternate.systemd.services;
in
  assert clean direct && clean alternate;
  assert !(direct.systemd.services.jellyfin.environment ? HTTPS_PROXY);
  assert !(direct.systemd.services.flaresolverr.environment ? PROXY_URL);
  assert !(direct.systemd.services ? tai-music-fetch);
  assert units.jellyfin.environment.HTTPS_PROXY == provider.proxy;
  assert units.flaresolverr.environment.PROXY_URL == provider.proxy;
  assert lib.all (name:
    lib.elem "test-guard.service" units.${name}.bindsTo
    && lib.elem "${name}.service" units.test-guard.before)
  ["radarr" "lidarr" "sonarr" "prowlarr" "seerr" "bazarr"];
  assert lib.all (name: let
    unit = units.${name};
  in
    lib.elem "test-guard.service" unit.bindsTo
    && lib.elem "test-guard.service" unit.after
    && lib.elem "test-tunnel.service" unit.wants
    && lib.elem "test-tunnel.service" unit.after
    && lib.elem "192.0.2.0/24" unit.serviceConfig.IPAddressDeny) ["tai-albums" "tai-soul"];
    builtins.seq direct.system.build.toplevel.drvPath (builtins.seq alternate.system.build.toplevel.drvPath true)
