{
  inputs,
  self,
  ...
}: {
  config,
  lib,
  ...
}: let
  homeLan = import ../../lib/lan-plan.nix {inherit lib;} (import ../../profiles/home-lan.nix);
  volumes = import ./_volumes.nix {inherit lib;};
  inherit (config.sanctum) media;
  secrets = (import ../_secrets.nix).tai-lung;
  admin = config.features.user-account.name;
  public.allowedNetworks = lib.mkDefault [];
in {
  imports = [
    (import ./_minecraft.nix {inherit inputs;})
    inputs.sops-nix.nixosModules.default
    self.modules.nixos.user-account
    ./_accounts.nix
    self.nixosModules.deploy-rs-server
    ./_ssh.nix
    ./_deploy-sudo.nix
    ./_operator.nix
    (import ./_lan.nix {inherit homeLan;})
    ./_tailscale.nix
    (import ./_homepage.nix {widgetKeys = secrets.homepage;})
    ./_private.nix
    ./_openvpn-manual.nix
    # self.nixosModules.general
    self.nixosModules.sanctum
    self.nixosModules.sanctum-media-browsec
    (import ./_media-storage.nix {inherit volumes;})
    ./_media.nix
    (import ./_media-services.nix {inherit homeLan;})
    self.nixosModules.rex-session
  ];

  features.rex-session.user = admin;

  sops = {
    defaultSopsFile = secrets.file;
    defaultSopsFormat = "yaml";
    age.keyFile = "${config.users.users.${admin}.home}/.config/sops/age/keys.txt";
  };

  sanctum = {
    cockpit = public;
    pecunia = {
      api = {
        tokenSecret = secrets.pecunia.api.PECUNIA_API_TOKEN;
        tailnetPort = lib.mkIf (config.features.mesh.link != null) (lib.mkDefault 9444);
      };
      bot = {
        tokenSecret = secrets.pecunia.bot.TELEGRAM_BOT_TOKEN;
        ownerSecret = secrets.pecunia.bot.PECUNIA_TELEGRAM_ID;
      };
    };
    vaultwarden = public;
    homepage = {
      title = config.sanctum.displayName;
      overview.mediaDisk = media.mediaDir;
    };
    microbin = public;
    skinem =
      public
      // {
        secrets = secrets.skinem;
        environment = let
          relay = "https://skinem-telegram-relay.danogun.workers.dev";
        in {
          TELEGRAM_API_BASE = relay;
          WEBHOOK_URL = "${relay}/tg/webhook";
          TELEGRAM_LOGIN_API_BASE = relay;
          TELEGRAM_LOGIN_REDIRECT_URI = "${config.sanctum.services.skinem.url}/";
        };
      };
  };

  # The apex certificate expired in April 2026. ARI makes lego send its serial
  # as `replaces`, Let's Encrypt rejects the order with 404 because it no longer
  # knows that certificate, and lego only retries without it on 409. Drop this
  # once the certificate has renewed.
  security.acme.certs = lib.mkIf config.sanctum.nginx.enable {
    ${config.sanctum.domain}.extraLegoRenewFlags = ["--ari-disable"];
  };
}
