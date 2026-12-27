{deployActivationOnly}: {
  config,
  lib,
  ...
}: let
  cfg = config.features.deploy-rs.server;
  hash = "[0-9a-z]{32}";
  activation = "/nix/store/${hash}-activatable-nixos-system-${config.system.name}-[^/]+/activate-rs";
in {
  assertions = [
    {
      assertion = deployActivationOnly && !cfg.passwordlessSudo;
      message = "Tai Lung requires deployActivationOnly and forbids blanket passwordless sudo.";
    }
  ];
  security.sudo.extraRules = lib.optional (deployActivationOnly && cfg.enable) {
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
