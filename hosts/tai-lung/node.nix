{
  inputs,
  node,
}: let
  inherit (node) config;
  target = config.features.deploy-rs.server;
  inherit (config.features.mesh) link;
  identity =
    if target.enable
    then "tai-lung-deploy"
    else "server";
in
  if !config.services.openssh.enable
  then null
  else {
    hostname =
      if link == null
      then config.networking.hostName
      else link.endpoint;
    sshUser =
      if target.enable
      then target.user
      else config.features.user-account.name;
    sshOpts = [
      "-p"
      (toString config.sanctum.nginx.sshOverTls.sshPort)
      "-i"
      "~/.ssh/${identity}"
      "-o"
      "IdentitiesOnly=yes"
      "-o"
      "StrictHostKeyChecking=yes"
      "-o"
      "ForwardAgent=no"
    ];
    interactiveSudo = !target.enable;
    profiles.system = {
      user = "root";
      path = inputs.deploy-rs.lib.${node.pkgs.stdenv.hostPlatform.system}.activate.nixos node;
    };
  }
