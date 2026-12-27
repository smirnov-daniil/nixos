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
  inputs.nixpkgs.lib.optionalAttrs config.services.openssh.enable {
    tai-lung = {
      hostname =
        if link == null
        then config.networking.hostName
        else link.endpoint;
      sshUser =
        if target.enable
        then target.user
        else config.preferences.user.name;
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
    };
  }
