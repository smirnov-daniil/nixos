{
  lib,
  pkgs,
}: let
  inherit (lib) mkOption types;
  inherit (import ../profiles/appearance.nix) cursor;
  optionalPackage = default:
    mkOption {
      type = types.nullOr types.package;
      inherit default;
    };
  positive = default:
    mkOption {
      type = types.ints.positive;
      inherit default;
    };
  string = default:
    mkOption {
      type = types.nonEmptyStr;
      inherit default;
    };
in {
  defaultPanel = packages: {
    terminal,
    terminalExecArgs,
    notificationServer,
    ...
  }: let
    roles = import ./_desktop-roles.nix {inherit lib;};
    command = (roles.terminal terminal terminalExecArgs).command;
  in
    import ./_quickshell-panel.nix {
      inherit pkgs;
      external = notificationServer != null;
      shell = packages.quickshellWrapped.override {terminalCommand = command;};
    };
  apps = lib.mapAttrs (_: optionalPackage) {
    inherit (pkgs) localsend mpv obs-studio vscode;
    telegram = pkgs.telegram-desktop;
  };
  audioPackage = optionalPackage pkgs.pavucontrol;
  keyboard = mkOption {
    type = types.submodule {
      options = {
        modifier = mkOption {
          type = types.enum ["Super" "Alt"];
          default = "Super";
        };
        layout = string "us,ru";
        options = mkOption {
          type = types.str;
          default = "caps:escape";
        };
        repeatRate = positive 40;
        repeatDelay = positive 250;
      };
    };
    default = {};
  };
  cursor = mkOption {
    type = types.submodule {
      options = {
        package = mkOption {
          type = types.package;
          default = pkgs.vanilla-dmz;
        };
        name = string cursor.name;
        size = positive cursor.size;
      };
    };
    default = {};
  };
  terminalExecArgs = mkOption {
    type = types.listOf types.str;
    default = (import ./_desktop-roles.nix {inherit lib;}).terminalExecArgs;
  };
  webApps = browser:
    mkOption {
      apply = apps:
        if browser == null
        then []
        else apps;
      type = types.listOf (types.submodule {
        options = {
          key = mkOption {type = types.strMatching "[a-z0-9]";};
          ru = mkOption {
            type = types.strMatching "([a-z0-9]|а|б|в|г|д|е|ё|ж|з|и|й|к|л|м|н|о|п|р|с|т|у|ф|х|ц|ч|ш|щ|ъ|ы|ь|э|ю|я)";
          };
          desc = mkOption {type = types.nonEmptyStr;};
          url = mkOption {type = types.strMatching "https?://[^[:space:]]+";};
        };
      });
      default = [
        {
          key = "d";
          ru = "в";
          desc = "Discord";
          url = "https://discord.com/app";
        }
        {
          key = "m";
          ru = "ь";
          desc = "YouTube Music";
          url = "https://music.youtube.com";
        }
      ];
    };
}
