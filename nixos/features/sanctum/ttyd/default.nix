import ../_service.nix "ttyd" ({
  cfg,
  config,
  http,
  inputs,
  lib,
  pkgs,
  sanctum,
  self,
  ...
}: let
  service = sanctum.services.ttyd;
  nginx = config.services.nginx;
  runDir = "ttyd";
  socket = "/run/${runDir}/terminal.sock";
  auth = "ttyd-auth";
  authFile = "/run/${auth}/htpasswd";
  # Run the user's login shell directly; ttyd itself runs unprivileged.
  userShell = config.users.users.${cfg.user}.shell;
  shellExe =
    if builtins.isString userShell
    then userShell
    else "${userShell}${userShell.shellPath or "/bin/sh"}";
in {
  imports = [inputs.sops-nix.nixosModules.default self.nixosModules.sanctum-nginx];
  description = "browser terminal (ttyd) behind nginx with mandatory HTTP basic auth";
  options = {
    user = lib.mkOption {
      type = lib.types.str;
      default = sanctum.terminalUser;
      description = "Account whose login shell the terminal opens; ttyd runs as this user.";
    };
    username = lib.mkOption {
      type = lib.types.strMatching "[a-zA-Z0-9_][a-zA-Z0-9_.@-]*";
      default = cfg.user;
      description = "HTTP basic auth login; the password is the `ttyd` SOPS secret.";
    };
  };

  registry = {
    domain = lib.mkDefault "terminal.${sanctum.domain}";
    reverseProxy = false;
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
    sops.secrets.ttyd.restartUnits = ["${auth}.service"];
    assertions = [
      {
        assertion = sanctum.nginx.enable;
        message = "sanctum.ttyd requires sanctum.nginx.enable.";
      }
      {
        assertion = !service.reverseProxy && service.port == null && config.services.ttyd.passwordFile == null && config.services.ttyd.socket == socket;
        message = "sanctum.ttyd uses nginx authentication and a private Unix socket. Disable port and password overrides.";
      }
    ];
    sanctum.nginx.enable = lib.mkDefault true;

    services.nginx.virtualHosts = http.secure service.domain {
      extraConfig = http.access service.allowedNetworks;
      locations."/" = lib.mkMerge [
        (http.proxy service.domain)
        {
          basicAuthFile = authFile;
          proxyPass = "http://unix:${socket}:";
          proxyWebsockets = true;
          extraConfig = ''proxy_set_header Authorization "";'';
        }
      ];
    };

    systemd.services = {
      ${auth} = {
        description = "Prepare the nginx password file for the terminal";
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          LoadCredential = "password:${config.sops.secrets.ttyd.path}";
          DynamicUser = true;
          Group = nginx.group;
          RuntimeDirectory = auth;
          RuntimeDirectoryMode = "0750";
          UMask = "0027";
          PrivateNetwork = true;
          ProtectHome = true;
          NoNewPrivileges = true;
        };
        script = ''
          set -eu
          password=$(<"$CREDENTIALS_DIRECTORY/password")
          [[ -n "$password" && "$password" != *$'\n'* ]]
          ${pkgs.apacheHttpd}/bin/htpasswd -ni5 -r 30000 ${lib.escapeShellArg cfg.username} <<< "$password" > "${authFile}"
        '';
      };
      ttyd = {
        requires = ["${auth}.service"];
        after = ["${auth}.service"];
        partOf = ["${auth}.service"];
        serviceConfig = {
          RuntimeDirectory = runDir;
          RuntimeDirectoryMode = "0710";
          ExecStartPre = "${pkgs.acl}/bin/setfacl -m g::---,u:${nginx.user}:--x,d:g::---,d:u:${nginx.user}:rw- /run/${runDir}";
        };
      };
    };

    services.ttyd = {
      enable = true;
      inherit socket;
      inherit (cfg) user;
      entrypoint = [shellExe "-l"];
      writeable = true;
      # Origin must match the proxied Host; blocks cross-site WebSocket hijacking.
      checkOrigin = true;
      clientOptions = {
        fontSize = "14";
        enableSixel = "true";
      };
    };
  };
})
