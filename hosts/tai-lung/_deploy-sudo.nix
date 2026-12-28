{
  config,
  lib,
  ...
}: let
  cfg = config.features.deploy-rs.server;
  inherit (config.access) deployActivationOnly;
  hash = "[0-9a-z]{32}";
  activation = "/nix/store/${hash}-activatable-nixos-system-${config.system.name}-[^/]+/activate-rs";
in {
  options.access.deployActivationOnly = lib.mkEnableOption "restricted deploy-rs activation on Tai Lung";
  config.assertions = [
    {
      assertion = deployActivationOnly && !cfg.passwordlessSudo;
      message = "Tai Lung requires deployActivationOnly and forbids blanket passwordless sudo.";
    }
  ];
  config.security.sudo.extraRules = lib.optional (deployActivationOnly && cfg.enable) {
    users = [cfg.user];
    runAs = "root";
    commands =
      map (command: {
        inherit command;
        options = ["NOPASSWD" "NOSETENV"];
      }) [
        "^${activation}$ ^(activate|wait|revoke) .+$"
        "/run/current-system/sw/bin/rm ^/tmp/deploy-rs-canary-${hash}$"
      ];
  };
}
