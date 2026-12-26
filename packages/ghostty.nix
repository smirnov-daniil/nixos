{
  inputs,
  self,
  lib,
  ...
}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: {
    # My primary flake terminal
    packages.terminal =
      ((import ./_desktop-roles.nix {inherit lib;}).select {
        inherit pkgs;
        inherit (self') packages;
      } {}).terminalPackage;

    packages.ghostty = let
      inherit (import ../lib/theme.nix self.theme) ansi hex;
      nixglhost = inputs.nix-gl-host.packages.${pkgs.stdenv.hostPlatform.system}.default;
      ghosttyWrapped =
        (inputs.wrappers.wrapperModules.ghostty.apply {
          inherit pkgs;
          settings = {
            gtk-titlebar = false;
            mouse-hide-while-typing = true;
            window-show-tab-bar = "never";
            # window-decoration = false;
            #
            quick-terminal-position = "center";
            quick-terminal-size = "25%";

            palette = lib.imap0 (index: color: "${toString index}=${color}") ansi;

            background = hex.background;
            cursor-color = hex.text;
            foreground = hex.text;
            selection-background = hex.selection;
            selection-foreground = hex.text;

            # Multiplexing (splits/tabs/zoom) and scrollback are handled by the terminal workspace,
            # so ghostty's defaults for them are dropped wholesale: "clear"
            # removes every binding set up to this point, including ghostty's
            # own defaults, and only the entries below survive.
            keybind = [
              "clear"

              # clipboard and selection
              "copy=copy_to_clipboard:mixed"
              "paste=paste_from_clipboard"
              "performable:ctrl+c=copy_to_clipboard"
              "performable:ctrl+v=paste_from_clipboard"
              "ctrl+shift+c=copy_to_clipboard:mixed"
              "ctrl+shift+v=paste_from_clipboard"
              "ctrl+insert=copy_to_clipboard:mixed"
              "shift+insert=paste_from_selection"
              "ctrl+shift+a=select_all"
              "shift+arrow_left=adjust_selection:left"
              "shift+arrow_right=adjust_selection:right"
              "shift+arrow_up=adjust_selection:up"
              "shift+arrow_down=adjust_selection:down"

              # font size, as W3C physical key codes so no "=" needs escaping
              "ctrl+equal=increase_font_size:1"
              "ctrl+minus=decrease_font_size:1"
              "ctrl+digit_0=reset_font_size"

              # window and ghostty-local UI
              "ctrl+enter=toggle_fullscreen"
              "ctrl+shift+q=quit"
              "alt+f4=close_window"
              "ctrl+shift+comma=reload_config"
              "ctrl+shift+i=inspector:toggle"
              "ctrl+shift+p=toggle_command_palette"
            ];
          };
        }).wrapper;
    in
      # Launch ghostty through nixglhost so it picks up the host's NVIDIA
      # OpenGL drivers on non-NixOS. symlinkJoin keeps the wrapper's desktop
      # file, terminfo and shell integration; only the entrypoint is replaced.
      #
      # On NixOS nixglhost must be skipped: its driver scan includes
      # /run/opengl-driver/lib, so it "finds" the NVIDIA driver and pins
      # __EGL_VENDOR_LIBRARY_DIRS to an NVIDIA-only vendor dir, hiding Mesa.
      # On a PRIME-offload host (gru) that kills GL context creation unless
      # the whole session runs under nvidia-offload.
      pkgs.symlinkJoin {
        name = "ghostty-nixglhost";
        paths = [ghosttyWrapped];
        postBuild = ''
          rm $out/bin/ghostty
          cat > $out/bin/ghostty <<EOF
          #!${pkgs.runtimeShell}
          if [ -e /etc/NIXOS ]; then
            exec ${ghosttyWrapped}/bin/ghostty "\$@"
          fi
          exec ${nixglhost}/bin/nixglhost -- ${ghosttyWrapped}/bin/ghostty "\$@"
          EOF
          chmod +x $out/bin/ghostty

          # Repoint the desktop launcher at the nixglhost entrypoint so menu
          # launches also pick up the host OpenGL drivers (the upstream
          # desktop file hardcodes the raw ghostty binary path).
          desktop=$out/share/applications/com.mitchellh.ghostty.desktop
          if [ -e "$desktop" ]; then
            src=$(readlink -f "$desktop")
            rm -f "$desktop"
            sed "s|^Exec=[^ ]*/bin/ghostty|Exec=$out/bin/ghostty|" "$src" > "$desktop"
          fi
        '';
        meta = (ghosttyWrapped.meta or {}) // {mainProgram = "ghostty";};
      };
  };
}
