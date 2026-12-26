{
  inputs,
  lib,
  self,
  ...
}: {
  perSystem = {pkgs, ...}: let
    inherit (self) theme;
    inherit (import ./_editor-settings.nix theme) colors keys nix;
    # base16 -> helix theme generated from theme.nix (self.theme).
    flakeTheme = {
      "ui.background" = {bg = colors.background;};
      "ui.text" = {fg = colors.text;};
      "ui.text.focus" = {fg = "base06";};
      "ui.menu" = {
        fg = "base05";
        bg = "base01";
      };
      "ui.menu.selected" = {
        fg = "base01";
        bg = "base04";
      };
      "ui.menu.scroll" = {
        fg = "base04";
        bg = "base01";
      };
      "ui.linenr" = {fg = colors.lineNumber;};
      "ui.linenr.selected" = {fg = "base05";};
      "ui.popup" = {
        fg = "base05";
        bg = "base01";
      };
      "ui.popup.info" = {
        fg = "base05";
        bg = "base01";
      };
      "ui.window" = {fg = "base03";};
      "ui.selection" = {bg = colors.selection;};
      "ui.selection.primary" = {bg = colors.selection;};
      "ui.cursor" = {
        fg = "base05";
        modifiers = ["reversed"];
      };
      "ui.cursor.primary" = {
        fg = "base05";
        modifiers = ["reversed"];
      };
      "ui.cursor.match" = {
        fg = "base0A";
        modifiers = ["underlined"];
      };
      "ui.cursorline.primary" = {bg = "base01";};
      "ui.virtual.whitespace" = {fg = colors.whitespace;};
      "ui.virtual.ruler" = {bg = "base01";};
      "ui.virtual.indent-guide" = {fg = "base03";};
      "ui.virtual.inlay-hint" = {fg = colors.inlayHint;};
      "ui.help" = {
        fg = "base06";
        bg = "base01";
      };
      "ui.gutter" = {bg = "base00";};
      "ui.statusline" = {
        fg = "base04";
        bg = "base01";
      };
      "ui.statusline.inactive" = {
        fg = "base03";
        bg = "base01";
      };
      "ui.statusline.normal" = {
        fg = "base01";
        bg = "base0D";
      };
      "ui.statusline.insert" = {
        fg = "base01";
        bg = "base0B";
      };
      "ui.statusline.select" = {
        fg = "base01";
        bg = "base0E";
      };

      "comment" = {
        fg = colors.comment;
        modifiers = ["italic"];
      };
      "variable" = colors.variable;
      "variable.builtin" = "base09";
      "variable.parameter" = colors.variable;
      "variable.other.member" = colors.variable;
      "constant" = "base09";
      "constant.builtin" = "base09";
      "constant.character" = "base0C";
      "constant.character.escape" = "base0C";
      "constant.numeric" = "base09";
      "string" = colors.string;
      "string.regexp" = "base0C";
      "string.special" = "base0D";
      "label" = "base0E";
      "type" = colors.type;
      "type.builtin" = colors.type;
      "type.enum.variant" = "base09";
      "constructor" = "base0D";
      "function" = colors.function;
      "function.builtin" = colors.function;
      "function.method" = colors.function;
      "function.macro" = "base0E";
      "attribute" = colors.attribute;
      "keyword" = colors.keyword;
      "keyword.control" = colors.keyword;
      "keyword.directive" = colors.keyword;
      "operator" = colors.operator;
      "punctuation" = "base05";
      "punctuation.delimiter" = "base05";
      "punctuation.bracket" = "base05";
      "namespace" = "base0A";
      "special" = "base0D";

      "markup.heading" = "base0D";
      "markup.heading.marker" = "base03";
      "markup.list" = "base08";
      "markup.bold" = {
        fg = "base0A";
        modifiers = ["bold"];
      };
      "markup.italic" = {
        fg = "base0E";
        modifiers = ["italic"];
      };
      "markup.strikethrough" = {modifiers = ["crossed_out"];};
      "markup.link.url" = {
        fg = "base09";
        modifiers = ["underlined"];
      };
      "markup.link.text" = "base08";
      "markup.link.label" = "base0C";
      "markup.quote" = "base0C";
      "markup.raw" = "base0B";

      "diff.plus" = "base0B";
      "diff.minus" = "base08";
      "diff.delta" = "base09";

      "error" = colors.error;
      "warning" = colors.warning;
      "info" = colors.info;
      "hint" = colors.hint;
      "diagnostic.error" = {
        underline = {
          color = colors.error;
          style = "curl";
        };
      };
      "diagnostic.warning" = {
        underline = {
          color = colors.warning;
          style = "curl";
        };
      };
      "diagnostic.info" = {
        underline = {
          color = colors.info;
          style = "curl";
        };
      };
      "diagnostic.hint" = {
        underline = {
          color = colors.hint;
          style = "curl";
        };
      };

      palette = {
        inherit
          (theme)
          base00
          base01
          base02
          base03
          base04
          base05
          base06
          base07
          base08
          base09
          base0A
          base0B
          base0C
          base0D
          base0E
          base0F
          ;
      };
    };
  in {
    packages.helix = let
      config = {
        inherit pkgs;
        themes.flake = flakeTheme;
        settings = {
          theme = "flake";
          editor = {
            line-number = "relative";
            mouse = false;
            auto-completion = true;
            auto-format = true;
            auto-info = true;
            idle-timeout = 0;
            cursor-shape = {
              normal = "block";
              insert = "bar";
              select = "underline";
            };
            lsp = {
              display-inlay-hints = true;
              display-messages = true;
            };
            indent-guides = {
              render = true;
            };
          };
          keys.normal = {
            space = {
              ${keys.open} = "file_picker";
              ${keys.save} = ":w";
              ${keys.quit} = ":q";
            };
          };
        };
        languages = {
          language = [
            {
              name = "nix";
              language-servers = [nix.server];
              auto-format = true;
              formatter = {
                command = lib.getExe' pkgs.${nix.formatter} nix.formatter;
                args = nix.formatterArgs;
              };
            }
            {
              name = "rust";
              language-servers = ["rust-analyzer"];
              auto-format = true;
              formatter = {
                command = "rustfmt";
              };
            }
            {
              name = "haskell";
              language-servers = ["haskell-language-server"];
              auto-format = true;
              formatter = {
                command = "stylish-haskell";
              };
            }
            {
              name = "cpp";
              language-servers = ["clangd"];
              auto-format = true;
              formatter = {
                command = "${pkgs.clang-tools}/bin/clang-format";
              };
            }
            {
              name = "c";
              language-servers = ["clangd"];
              auto-format = true;
              formatter = {
                command = "${pkgs.clang-tools}/bin/clang-format";
              };
            }
            {
              name = "cmake";
              language-servers = ["cmake-language-server"];
            }
            {
              name = "json";
              language-servers = ["vscode-json-language-server"];
              auto-format = true;
            }
            {
              name = "markdown";
              language-servers = ["marksman"];
            }
          ];

          language-server = {
            rust-analyzer = {
              command = "rust-analyzer";
              config.check = {
                command = "clippy";
              };
            };
            ${nix.server} = {
              command = lib.getExe' pkgs.${nix.server} nix.server;
            };
            haskell-language-server = {
              command = "haskell-language-server";
              args = ["--lsp"];
              config = {
                haskell = {
                  formattingProvider = "stylish-haskell";
                  checkProject = true;
                };
              };
            };
            clangd = {
              command = "${pkgs.clang-tools}/bin/clangd";
              args = ["--background-index" "--clang-tidy"];
            };
            cmake-language-server = {
              command = "${pkgs.cmake-language-server}/bin/cmake-language-server";
            };
            vscode-json-language-server = {
              command = "${pkgs.vscode-langservers-extracted}/bin/vscode-json-language-server";
              args = ["--stdio"];
            };
            marksman = {
              command = "${pkgs.marksman}/bin/marksman";
              args = ["server"];
            };
          };
        };
      };
      wrapped = (inputs.wrappers.wrapperModules.helix.apply config).wrapper;
    in
      wrapped.overrideAttrs (old: {
        passthru =
          (old.passthru or {})
          // {
            editorConfig = {inherit (config) themes settings languages;};
          };
      });
  };
}
