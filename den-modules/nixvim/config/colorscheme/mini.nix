{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-mini = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:

      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;
      in
      {
        custom.colorscheme = {
          "MiniMapNormal" = {
            fg = u.color.hsvDarken 0.25 palette.foreground;
            bg = u.color.hsvDarken 0.10 palette.background;
          };
        };
      };
  };
}
