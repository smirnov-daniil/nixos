let
  proverkacheka = "shared/proverkacheka/token";
in {
  gru = {
    file = ./gru/secrets/secrets.yaml;
    browsec = "browsec/credentials";
    wg0 = "wireguard/wg0-env";
  };

  tai-lung = {
    file = ./tai-lung/secrets/secrets.yaml;
    skinem = {
      TELEGRAM_BOT_TOKEN = "skinem/telegram/bot-token";
      WEBHOOK_SECRET = "skinem/telegram/webhook-secret";
      TELEGRAM_GROUPS_SECRET = "skinem/telegram/groups-secret";
      TELEGRAM_LOGIN_CLIENT_SECRET = "skinem/telegram/login-client-secret";
      TELEGRAM_LOGIN_SUBJECT_SECRET = "skinem/telegram/login-subject-secret";
      PROVERKACHEKA_TOKEN = proverkacheka;
    };
    pecunia = {
      bot = {
        TELEGRAM_BOT_TOKEN = "pecunia/telegram/bot-token";
        PECUNIA_TELEGRAM_ID = "shared/telegram/owner-id";
      };
      api.PECUNIA_API_TOKEN = "pecunia/api-token";
      fetch.PROVERKACHEKA_TOKEN = proverkacheka;
    };
    homepage = [
      "JELLYFIN_KEY"
      "SEERR_KEY"
      "SONARR_KEY"
      "RADARR_KEY"
      "PROWLARR_KEY"
      "QBITTORRENT_USERNAME"
      "QBITTORRENT_PASSWORD"
    ];
  };
}
