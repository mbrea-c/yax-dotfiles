{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-cmp = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;
      in
      {
        custom.colorscheme = {
          "PMenu" = {
            link = "NormalFloat";
          };
          "CmpGhostText" = {
            fg = palette.color8;
          };
          "CmpItemAbbrDeprecated" = {
            strikethrough = true;
            fg = palette.color8;
          };
          "CmpItemAbbrMatch" = {
            fg = palette.blue;
          };
          "CmpItemAbbrMatchFuzzy" = {
            fg = palette.blue;
          };
          "CmpItemMenu" = {
            fg = palette.green;
            italic = true;
          };
          "CmpItemKindVariable" = {
            fg = u.color.hsvDarken 0.1 palette.cyan;
          };
          "CmpItemKindField" = {
            fg = u.color.hsvDarken 0.1 palette.cyan;
          };
          "CmpItemKindInterface" = {
            fg = u.color.hsvDarken 0.1 palette.cyan;
          };
          "CmpItemKindText" = {
            fg = u.color.hsvDarken 0.1 palette.green;
          };
          "CmpItemKindFunction" = {
            fg = u.color.hsvDarken 0.1 palette.magenta;
          };
          "CmpItemKindMethod" = {
            fg = u.color.hsvDarken 0.1 palette.magenta;
          };
          "CmpItemKindKeyword" = {
            fg = u.color.hsvDarken 0.1 palette.green;
          };
          "CmpItemKindProperty" = {
            fg = u.color.hsvDarken 0.1 palette.cyan;
          };
          "CmpItemKindUnit" = {
            fg = palette.foreground;
          };
          "CmpItemKindSnippet" = {
            fg = u.color.hsvDarken 0.1 palette.green;
          };
          "CmpItemKindCopilot" = {
            fg = u.color.hsvDarken 0.1 (
              u.color.hsvDesaturate 0.2 (u.color.hsvMix 0.5 palette.red palette.blue)
            );
          };
          "CmpItemKindCodeium" = {
            fg = u.color.hsvDarken 0.1 (
              u.color.hsvDesaturate 0.2 (u.color.hsvMix 0.5 palette.red palette.blue)
            );
          };
        };
      };
  };

}
