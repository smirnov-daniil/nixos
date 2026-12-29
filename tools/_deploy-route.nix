cfg: let
  inherit (cfg.sanctum) domain nginx;
  inherit (cfg.features.mesh) link;
  target = cfg.features.deploy-rs.server;
  ssh = nginx.sshOverTls;
in {
  inherit domain;
  mesh =
    if link == null
    then null
    else {inherit (link) endpoint directIPv4Probe;};
  auto = !target.enable || builtins.elem "mesh" cfg.access.deployFrom;
  lan = !target.enable || (builtins.elem "lan" cfg.access.deployFrom && target.lanNetworks != []);
  user = cfg.features.user-account.name;
  port = ssh.sshPort;
  publicPort =
    if nginx.enable && ssh.enable && ssh.plainSsh
    then nginx.httpsPort
    else null;
}
