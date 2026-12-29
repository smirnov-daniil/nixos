{
  self,
  inputs,
  ...
}: {
  perSystem = {
    pkgs,
    lib,
    system,
    ...
  }: let
    gru = self.nixosConfigurations.gru.config;
    host = gru.desktop-session;
    variant = options:
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          self.modules.nixos.niri
          self.modules.nixos.umbriel
          self.modules.nixos.ghostty
          self.modules.nixos.foot
          self.modules.nixos.quickshell
          self.modules.nixos.mako
          self.modules.nixos.zen
          self.modules.nixos.chromium
          self.modules.nixos.apps
          self.modules.nixos.gtk
          self.modules.nixos.display-mirror
          {
            desktop.enable = true;
            desktop.panel.quickshell.enable = lib.mkDefault true;
            programs.niri.enable = lib.mkDefault true;
            desktop.ghostty.primary = lib.mkDefault true;
            boot.isContainer = true;
            system.stateVersion = "25.11";
            nixpkgs.config.allowUnfree = true;
            features.display-mirror.enable = true;
          }
          options
        ];
      }).config;
    ordered = defaultSession:
      variant {
        programs.umbriel.enable = true;
        services.displayManager.defaultSession = defaultSession;
      };
    reverse = ordered "umbriel";
    forward = ordered "niri";
    invalid = settings: lib.any (check: !check.assertion && lib.hasPrefix "Enable a Wayland session" check.message) (variant settings).assertions;
    configToml = cfg: cfg.environment.etc."xdg/umbriel/config.toml".source;
    primary = variant {desktop.zen.primary = true;};
    unmanaged = variant {
      desktop.enable = lib.mkForce false;
      desktop.zen.primary = true;
      programs.umbriel.enable = true;
    };
    both = variant {
      desktop.chromium.primary = true;
      desktop.ghostty.primary = false;
      desktop.foot = {
        primary = true;
        execArgs = ["--title=Menu item" "-e"];
      };
      features.apps = {
        enable = true;
        packages.telegram = pkgs.hello;
        packages.mpv = null;
      };
      programs.umbriel.enable = true;
      services.displayManager.defaultSession = "niri";
      desktop.panel.quickshell.package = pkgs.quickshell;
      desktop-session = {
        icons = {
          name = "Adwaita";
          package = pkgs.adwaita-icon-theme;
        };
        keyboard = {
          layout = "us,de";
          repeatRate = 33;
          modifier = "Alt";
        };
        shortcuts = {
          menu = "Mod+I";
          terminal = ["Mod+Return" "Mod+T"];
          layout = "Mod+Escape";
          session = [];
          browser = "Mod+B";
          telegram = "Mod+Y";
        };
        webApps = [
          {
            key = "p";
            ru = "з";
            desc = "Player";
            url = "https://player.example/";
          }
        ];
      };
    };
    alternative = variant {
      features.display-mirror.enable = lib.mkForce false;
      programs.niri.enable = false;
      programs.umbriel.enable = true;
      desktop-session = {
        loginManager = "ly";
        audioPackage = null;
      };
    };
    rejected = options: !(builtins.tryEval (variant options).programs.niri.package.drvPath).success;
    failed = settings:
      rejected {
        desktop.zen.primary = true;
        desktop-session = settings;
      };
    niri = primary.programs.niri.package;
    other = both.programs.niri.package;
    sessions = both.services.displayManager.sessionData.desktops;
    alt = configToml alternative;
    toml = configToml both;
    shell = both.desktop.panel.provider.package;
    foot = lib.getExe pkgs.foot;
    browser = lib.getExe pkgs.chromium;
  in {
    checks.desktop-actions = import ./_desktop-actions.nix {
      inherit inputs self system pkgs lib variant primary both alternative;
    };
    checks.desktop-login-vm = import ./packages/quickshell/_login.nix {
      inherit pkgs;
      desktopSession.imports = [self.modules.nixos.gtk self.modules.nixos.niri self.modules.nixos.umbriel self.modules.nixos.foot self.modules.nixos.quickshell self.modules.nixos.mako];
    };
    checks.umbriel-session-vm = import ./packages/quickshell/_umbriel.nix {
      inherit pkgs;
      session = variant {
        features.display-mirror.enable = lib.mkForce false;
        desktop.ghostty.primary = false;
        desktop.foot.primary = true;
        desktop.browser = pkgs.foot;
        programs.niri.enable = false;
        programs.umbriel.enable = true;
      };
    };
    checks.gru-desktop = assert lib.elem gru.services.displayManager.defaultSession gru.services.displayManager.sessionData.sessionNames;
    assert gru.services.greetd.enable == (host.loginManager == "greetd");
    assert gru.services.displayManager.ly.enable == (host.loginManager == "ly");
    assert invalid {programs.niri.enable = false;};
    assert invalid {programs.umbriel.enable = true;};
    assert invalid {services.displayManager.defaultSession = "umbriel";};
    assert invalid {
      programs.umbriel.enable = true;
      services.displayManager.defaultSession = "missing";
    };
    assert !(primary.environment.etc ? "xdg/umbriel/config.toml");
    assert reverse.services.displayManager.defaultSession == "umbriel";
    assert lib.hasSuffix "--cmd ${reverse.programs.umbriel.package}/bin/start-umbriel" reverse.services.greetd.settings.default_session.command;
    assert lib.hasSuffix "--cmd niri-session" forward.services.greetd.settings.default_session.command;
    assert reverse.programs.niri.package.drvPath == forward.programs.niri.package.drvPath;
    assert (configToml reverse).drvPath == (configToml forward).drvPath;
    assert reverse.desktop.panel.provider.package.drvPath == forward.desktop.panel.provider.package.drvPath;
    assert primary.programs.niri.enable && !primary.programs.umbriel.enable;
    assert (variant {
      desktop.zen.primary = true;
      programs.niri.package = pkgs.niri;
    }).programs.niri.package.drvPath
    == niri.drvPath;
    assert lib.hasInfix "--kb-sessions 2" both.services.greetd.settings.default_session.command;
    assert both.services.displayManager.defaultSession == "niri";
    assert both.desktop.browser == pkgs.chromium;
    assert lib.elem pkgs.hello both.environment.systemPackages && !lib.elem pkgs.mpv both.environment.systemPackages;
    assert rejected {desktop.panel.quickshell.enable = false;};
    assert rejected {
      desktop.notifications.mako.enable = true;
      desktop-session.shortcuts.history = "Mod+N";
    };
    assert failed {shortcuts.telegram = "Mod+Y";};
    assert lib.all (key: !(both.environment.variables ? ${key}) && !(both.environment.sessionVariables ? ${key})) ["TERMINAL" "FLAKE_TERMINAL_COMMAND" "BROWSER" "GTK_THEME" "XCURSOR_THEME" "XCURSOR_SIZE"];
    assert lib.all (name: builtins.intersectAttrs unmanaged.desktop-session.environment unmanaged.systemd.user.services.${name}.environment == {}) ["niri" "umbriel"];
    assert both.desktop-session.environment.BROWSER == browser;
    assert both.desktop-session.environment.TERMINAL == foot;
    assert both.desktop.panel.provider.package.iconTheme == "Adwaita";
    assert lib.elem pkgs.adwaita-icon-theme both.environment.systemPackages;
    assert lib.all (version: lib.hasInfix "gtk-icon-theme-name=Adwaita" both.environment.etc."xdg/gtk-${version}.0/settings.ini".text) ["3" "4"];
    assert !alternative.programs.niri.enable && alternative.programs.umbriel.enable;
    assert !alternative.services.greetd.enable && alternative.services.displayManager.ly.enable;
    assert alternative.services.displayManager.defaultSession == "umbriel";
    assert !(alternative.desktop-session.environment ? BROWSER);
    assert failed {shortcuts.menu = "Mod+Q";};
    assert failed {shortcuts.menu = "Ctrl+Super+v";};
    assert failed {shortcuts.menu = "Mod+1";};
    assert failed {
      keyboard.modifier = "Alt";
      shortcuts.menu = "Alt+Q";
    };
    assert failed {shortcuts.menu = "Mod+P";};
    assert failed {shortcuts.menu = "Win+WheelDown";};
    assert lib.all (ru:
      failed {
        webApps = [
          {
            key = "x";
            inherit ru;
            desc = "Web";
            url = "https://web.example/";
          }
        ];
      }) ["ц" "Ц" "ва"];
    assert rejected {desktop-session.shortcuts.browser = "Mod+B";};
    assert rejected {desktop.ghostty.primary = false;};
    assert rejected {desktop.foot.primary = true;};
    assert rejected {
      desktop.zen.primary = true;
      desktop.chromium.primary = true;
    };
    assert failed {
      webApps = [
        {
          key = "w";
          ru = "ц";
          desc = "Web";
          url = "https://web.example/";
        }
      ];
    };
      pkgs.runCommand "gru-desktop" {} ''
        test -f ${sessions}/share/wayland-sessions/niri.desktop
        test -f ${sessions}/share/wayland-sessions/umbriel.desktop
        export HOME="$TMPDIR"
        ${niri}/bin/niri validate
        ${other}/bin/niri validate
        ${alternative.programs.umbriel.package}/bin/umbriel config validate -c ${alt}
        ${both.programs.umbriel.package}/bin/umbriel config validate -c ${toml}
        for key in Mod+D Mod+S ${lib.escapeShellArgs primary.desktop-session.shortcuts.terminal} Mod+Space XF86AudioMute; do
          grep -Fq "\"$key\"" ${niri}/niri-config.kdl
          grep -Fq "$key" ${alt}
        done
        for key in Mod+I Mod+T Mod+B Mod+Y Mod+Escape; do
          grep -Fq "\"$key\"" ${other}/niri-config.kdl
          grep -Fq "$key" ${toml}
        done
        for config in ${other}/niri-config.kdl ${toml}; do
          if grep -Fq '"Mod+D"' "$config"; then exit 1; fi
          grep -Fq '${foot}' "$config"
          grep -Fq '${browser}' "$config"
          [[ $(<"$config") = *'${lib.getExe pkgs.hello}'* ]]
          grep -Fq 'us,de' "$config"
        done
        grep -A1 -F '"Mod+T"' ${other}/niri-config.kdl | grep -Fq '"spawn" "${foot}"'
        grep -A1 -F '"Mod+Escape"' ${other}/niri-config.kdl | grep -Fq 'switch-layout'
        grep -Fq '"mod-key" "Alt"' ${other}/niri-config.kdl
        grep -Fq 'mod_key = "Alt"' ${toml}
        grep -Fq 'keyboard-layout-next' ${toml}
        grep -Fq 'ipc call windows toggle' ${toml}
        grep -Fq 'overview-toggle' ${toml}
        grep -Fq 'Mod+WheelDown' ${toml}
        ${pkgs.jq}/bin/jq -e '.terminalCommand == ["${foot}", "--title=Menu item", "-e"]' ${shell.actionsFile}
        menu=$(grep -o '/nix/store/[a-z0-9]*-desktop-menu' ${other}/niri-config.kdl)
        grep -Fq '${browser}' "$menu"
        grep -Fq 'https://player.example/' "$menu"
        [[ $(<"$menu") = *'${lib.getExe pkgs.hello}'* ]]
        disabled=$(grep -o '/nix/store/[a-z0-9]*-desktop-menu' ${alt})
        if grep -Eq 'https?://|/bin/zen|Telegram|pavucontrol' "$disabled"; then exit 1; fi
        touch "$out"
      '';
  };
}
