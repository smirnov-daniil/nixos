{
  cfg,
  http,
  lib,
  service,
  webapp,
  webhook,
}: let
  securityHeaders = ''
    add_header Referrer-Policy "no-referrer" always;
    add_header X-Content-Type-Options "nosniff" always;
  '';
  static = tryFiles: cache: {
    inherit tryFiles;
    extraConfig = ''
      ${securityHeaders}
      add_header Cache-Control "${cache}" always;
    '';
  };
  uncached = static "$uri =404" "no-cache";
in {
  root = "${webapp}";
  extraConfig = ''
    ${http.access service.allowedNetworks}
    client_max_body_size 8m;
    access_log off;
    ${securityHeaders}
    add_header Cache-Control "no-store" always;
  '';
  locations = {
    "/" = static "$uri $uri/ =404" "no-cache";
    "/assets/" = static "$uri =404" "public, max-age=31536000, immutable";
    "/core/" = uncached;
    "= /sw.js" = uncached;
    "= /manifest.webmanifest" = uncached;
    "/skinem.v1.SplitService/" = lib.mkMerge [
      (http.proxy service.domain)
      {
        proxyPass = "http://127.0.0.1:${toString cfg.gatewayPort}";
        extraConfig = ''
          proxy_http_version 1.1;
          proxy_set_header Connection "";
          proxy_buffering off;
          proxy_cache off;
          proxy_read_timeout 3600s;
          proxy_send_timeout 60s;
        '';
      }
    ];
    "= /tg/webhook" = lib.mkIf webhook (lib.mkMerge [
      (http.proxy service.domain)
      {
        proxyPass = "http://127.0.0.1:${toString cfg.webhookPort}";
        extraConfig = "proxy_read_timeout 15s;";
      }
    ]);
  };
}
