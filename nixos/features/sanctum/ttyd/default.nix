import ../_service.nix "ttyd" ({
  cfg,
  config,
  inputs,
  lib,
  sanctum,
  ...
}: let
  # Run the user's login shell directly; ttyd itself runs unprivileged.
  userShell = config.users.users.${cfg.user}.shell;
  shellExe =
    if builtins.isString userShell
    then userShell
    else "${userShell}${userShell.shellPath or "/bin/sh"}";
in {
  imports = [inputs.sops-nix.nixosModules.default];
  description = "browser terminal (ttyd) behind nginx with mandatory HTTP basic auth";
  options = {
    user = lib.mkOption {
      type = lib.types.str;
      default = sanctum.terminalUser;
      description = "Account whose login shell the terminal opens; ttyd runs as this user.";
    };
    username = lib.mkOption {
      type = lib.types.str;
      default = cfg.user;
      description = "HTTP basic auth login; the password is the `ttyd` SOPS secret.";
    };
  };

  registry = {
    domain = lib.mkDefault "terminal.${sanctum.domain}";
    port = lib.mkDefault 7681;
    description = "Terminal in the browser";
    homepage = {
      enable = true;
      name = "Terminal";
      icon = "mdi-console";
      category = "Admin";
    };
  };

  config = {
    # Plain password string; loaded by systemd as a credential, so no owner needed.
    sops.secrets.ttyd = {};

    services.ttyd = {
      enable = true;
      interface = "127.0.0.1";
      inherit (cfg) port user username;
      entrypoint = [shellExe "-l"];
      writeable = true;
      # Origin must match the proxied Host; blocks cross-site WebSocket hijacking.
      checkOrigin = true;
      passwordFile = config.sops.secrets.ttyd.path;
      clientOptions = {
        fontSize = "14";
        enableSixel = "true";
      };
    };
  };
})
