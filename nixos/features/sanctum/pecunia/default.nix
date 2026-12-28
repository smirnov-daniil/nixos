import ../_service.nix "pecunia" ({
  cfg,
  config,
  inputs,
  lib,
  pkgs,
  self,
  ...
}: let
  ledger = "/var/lib/pecunia/main.beancount";
in {
  imports = [inputs.sops-nix.nixosModules.default (import ./_intake.nix {inherit self;}) self.modules.nixos.mesh-tailscale];
  description = "Read-only Fava and optional Pecunia receipt intake";
  options.port = lib.mkOption {
    type = lib.types.ints.between 1 65535;
    default = 5017;
    description = "Loopback port for Fava.";
  };
  config = {
    sanctum.tcpPorts.pecunia = [cfg.port];
    users.groups.pecunia = {};
    users.users.pecunia = {
      isSystemUser = true;
      group = "pecunia";
    };
    systemd.tmpfiles.rules = ["d /var/lib/pecunia 0750 root pecunia -"];
    systemd.services.pecunia = {
      description = "Pecunia ledger viewer";
      wantedBy = ["multi-user.target"];
      unitConfig.ConditionPathExists = ledger;
      serviceConfig = {
        User = "pecunia";
        Group = "pecunia";
        WorkingDirectory = "/var/lib/pecunia";
        ExecStartPre = "${pkgs.beancount}/bin/bean-check ${ledger}";
        ExecStart = "${lib.getExe pkgs.fava} --read-only --host 127.0.0.1 --port ${toString cfg.port} ${ledger}";
        Restart = "on-failure";
        RestartSec = 30;
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        NoNewPrivileges = true;
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
      };
    };
  };
})
