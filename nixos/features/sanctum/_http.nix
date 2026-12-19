{
  lib,
  sanctum,
}: let
  port = sanctum.nginx.httpsPort or 443;
  standard = port == 443;
  authority = domain: domain + lib.optionalString (!standard) ":${toString port}";
  url = domain: "https://${authority domain}";
in {
  inherit authority url;

  secure = domain: host:
    if standard
    then {
      ${domain} =
        host
        // {
          forceSSL = true;
          enableACME = true;
        };
    }
    else {
      ${domain} =
        host
        // {
          onlySSL = true;
          useACMEHost = domain;
        };
      "http://${domain}" = {
        serverName = domain;
        enableACME = true;
        default = host.default or false;
        locations."/".return = "301 ${url domain}$request_uri";
      };
    };

  access = networks:
    lib.optionalString (networks != []) (
      lib.concatMapStrings (network: "allow ${network};\n") networks
      + "deny all;\n"
    );

  proxy = domain:
    lib.optionalAttrs (!standard) {
      recommendedProxySettings = false;
      extraConfig = ''
        proxy_set_header Host ${authority domain};
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-Host ${authority domain};
        proxy_set_header X-Forwarded-Port ${toString port};
        proxy_set_header X-Forwarded-Server $hostname;
      '';
    };
}
