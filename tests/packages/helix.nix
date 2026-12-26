{...}: {
  perSystem = {
    pkgs,
    self',
    ...
  }: let
    inherit (self'.packages) helix;
    inherit (helix.editorConfig) settings languages themes;
    nix = builtins.filter (language: language.name == "nix") languages.language;
  in {
    checks.helix = assert settings.keys.normal.space
    == {
      space = "file_picker";
      w = ":w";
      q = ":q";
    };
    assert nix
    == [
      {
        name = "nix";
        language-servers = ["nixd"];
        auto-format = true;
        formatter = {
          command = "${pkgs.alejandra}/bin/alejandra";
          args = ["--quiet"];
        };
      }
    ];
    assert languages.language-server.nixd.command == "${pkgs.nixd}/bin/nixd";
    assert themes.flake."ui.selection.primary" == {bg = "base02";};
    assert themes.flake.comment
    == {
      fg = "base03";
      modifiers = ["italic"];
    };
    assert themes.flake."diagnostic.error".underline
    == {
      color = "base08";
      style = "curl";
    };
      pkgs.runCommand "helix-settings" {} ''
        export HOME="$TMPDIR"
        ${helix}/bin/hx --health nix
        touch "$out"
      '';
  };
}
