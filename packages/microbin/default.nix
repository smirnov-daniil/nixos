{
  perSystem = {pkgs, ...}: let
    highlightVersion = "11.11.1";
    nordHighlight = builtins.toFile "nord.css" (builtins.readFile ./nord.css);
    nordUi = builtins.toFile "nord_ui.css" (builtins.readFile ./nord_ui.css);
    highlightJsNix = pkgs.fetchurl {
      url = "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/${highlightVersion}/languages/nix.min.js";
      hash = "sha256-j4dmtrr8qUODoICuOsgnj1ojTAmxbKe00mE5sfElC/I=";
    };
    highlightJs = pkgs.fetchurl {
      url = "https://cdnjs.cloudflare.com/ajax/libs/highlight.js/${highlightVersion}/highlight.min.js";
      hash = "sha256-xKOZ3W9Ii8l6NUbjR2dHs+cUyZxXuUcxVMb7jSWbk4E=";
    };
  in {
    packages.microbin-nord = pkgs.microbin.overrideAttrs (previous: {
      postPatch =
        (previous.postPatch or "")
        + ''
          cp ${nordHighlight} templates/assets/highlight/highlight.min.css
          cp ${highlightJs} templates/assets/highlight/highlight.min.js
          cp ${highlightJsNix} templates/assets/highlight/nix.min.js
          echo "" >> templates/assets/water.css
          cat ${nordUi} >> templates/assets/water.css
          substituteInPlace templates/index.html \
            --replace-fail '<option value="auto">' '<option value="auto" selected>'
          substituteInPlace templates/upload.html \
            --replace-fail 'highlight.min.js"></script>' 'highlight.min.js"></script><script type="text/javascript" src="{{ args.public_path_as_str() }}/static/highlight/nix.min.js"></script>'
        '';
    });
  };
}
