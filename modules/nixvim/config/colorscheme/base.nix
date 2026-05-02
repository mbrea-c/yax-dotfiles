{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-base = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;
      in
      {
        custom.colorscheme = {
          "Normal" = {
            fg = palette.foreground;
            bg = palette.background;
          };
          "StatusLineNC" = {
            fg = palette.background;
            bg = palette.color8;
          };
          "StatusLine" = {
            fg = palette.background;
            bg = palette.foreground;
          };
          "SignColumn" = {
            bg = u.color.hsvDarken 0.1 palette.background;
            fg = palette.background;
          };
          "MsgArea" = {
            fg = palette.foreground;
            bg = palette.background;
          };
          "ModeMsg" = {
            fg = palette.foreground;
            bg = palette.background;
          };
          "MsgSeparator" = {
            fg = palette.foreground;
            bg = palette.background;
          };

          # Highlight references of symbol under cursor
          "LspReferenceText" = {
            bg = u.color.hsvLighten 0.2 palette.background;
          };
          "LspReferenceRead" = {
            bg = u.color.hsvLighten 0.2 palette.background;
            italic = true;
          };
          "LspReferenceWrite" = {
            bg = u.color.hsvLighten 0.2 palette.background;
            bold = true;
          };
          "LspInlayHint" = {
            fg = u.color.hsvLighten 0.2 palette.background;
          };

          # Spelling
          "SpellBad" = {
            fg = palette.color1;
            undercurl = true;
          };
          "SpellCap" = {
            fg = palette.color5;
            undercurl = true;
          };
          "SpellLocal" = {
            fg = palette.color3;
            undercurl = true;
          };
          "SpellRare" = {
            fg = palette.color6;
            undercurl = true;
          };

          "NormalNC" = {
            fg = palette.foreground;
            bg = palette.background;
          };

          "BlinkCmpMenuBorder" = {
            link = "FloatBorder";
          };
          "BlinkCmpSignatureHelpBorder" = {
            link = "FloatBorder";
          };
          "BlinkCmpDocBorder" = {
            link = "FloatBorder";
          };

          "Pmenu" = {
            fg = palette.foreground;
            bg = palette.background;
          };
          "PmenuSel" = {
            fg = palette.background;
            bg = palette.blue;
          };
          "WildMenu" = {
            fg = palette.color7;
            bg = palette.blue;
          };
          "Comment" = {
            fg = palette.color8;
          };
          "Folded" = {
            fg = palette.blue;
            bg = palette.background;
          };
          "FoldColumn" = {
            fg = palette.blue;
            bg = palette.background;
          };
          "LineNr" = {
            fg = palette.color8;
            bg = u.color.hsvDarken 0.1 palette.background;
          };
          "CursorLineNr" = {
            fg = u.color.hsvLighten 0.3 palette.color8;
            bold = true;
          };
          "CursorLine" = {
            bg = u.color.hsvLighten 0.1 palette.background;
          };
          "CursorColumn" = {
            bg = palette.background;
          };

          # Floats
          "FloatBorder" = {
            fg = u.color.hsvLighten 0.15 palette.color8;
            bg = u.color.hsvDarken 0.10 palette.background;
          };
          "NormalFloat" = {
            bg = u.color.hsvDarken 0.10 palette.background;
          };

          "WinSeparator" = {
            fg = u.color.hsvLighten 0.15 palette.color8;
          };

          "Visual" = {
            bg = palette.color8;
          };
          "VisualNOS" = {
            bg = palette.color8;
            fg = palette.red;
          };
        };
      };
  };

}
