{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-statusline = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;
        bg_dark = u.color.hsvDarken 0.2 palette.background;
      in
      {
        custom.colorscheme = {
          # Slant-separator transition groups: fg = the mode block's bg,
          # drawn over the dark middle bg. One per mini mode group.
          "MiniStatuslineModeNormalTrans" = {
            fg = palette.color4;
            bg = bg_dark;
          };
          "MiniStatuslineModeInsertTrans" = {
            fg = palette.color2;
            bg = bg_dark;
          };
          "MiniStatuslineModeVisualTrans" = {
            fg = palette.color6;
            bg = bg_dark;
          };
          "MiniStatuslineModeReplaceTrans" = {
            fg = palette.color11;
            bg = bg_dark;
          };
          "MiniStatuslineModeCommandTrans" = {
            fg = palette.color5;
            bg = bg_dark;
          };
          "MiniStatuslineModeOtherTrans" = {
            fg = palette.color3;
            bg = bg_dark;
          };
          "MiniStatuslineModeNormal" = {
            fg = palette.background;
            bg = palette.color4;
            bold = true;
          };
          "MiniStatuslineModeInsert" = {
            fg = palette.background;
            bg = palette.color2;
            bold = true;
          };
          "MiniStatuslineModeVisual" = {
            fg = palette.background;
            bg = palette.color6;
            bold = true;
          };
          "MiniStatuslineModeReplace" = {
            fg = palette.background;
            bg = palette.color11;
            bold = true;
          };
          "MiniStatuslineModeCommand" = {
            fg = palette.background;
            bg = palette.color5;
            bold = true;
          };
          "MiniStatuslineModeOther" = {
            fg = palette.background;
            bg = palette.color3;
            bold = true;
          };
          "MiniStatuslineDevinfo" = {
            fg = palette.color7;
            bg = bg_dark;
          };
          "MiniStatuslineFilename" = {
            fg = palette.foreground;
            bg = bg_dark;
          };
          "MiniStatuslineFileinfo" = {
            fg = palette.foreground;
            bg = bg_dark;
          };
          "MiniStatuslineInactive" = {
            fg = palette.color7;
            bg = palette.background;
          };
        };
      };
  };
}
