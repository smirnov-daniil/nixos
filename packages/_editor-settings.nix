theme: let
  inherit (import ../lib/theme.nix theme) roles;
in {
  keys = {
    open = "space";
    save = "w";
    quit = "q";
  };

  nix = {
    server = "nixd";
    formatter = "alejandra";
    formatterArgs = ["--quiet"];
  };

  colors = {
    inherit (roles) text background selection error warning;
    lineNumber = roles.muted;
    whitespace = roles.muted;
    type = "base0A";
    variable = "base08";
    function = "base0D";
    string = "base0B";
    keyword = "base0E";
    operator = "base05";
    attribute = "base0A";
    comment = roles.muted;
    info = roles.primary;
    hint = roles.accent;
    inlayHint = roles.muted;
  };
}
