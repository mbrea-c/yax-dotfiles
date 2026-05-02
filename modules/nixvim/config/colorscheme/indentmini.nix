{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-indentmini = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;

        lighten = u.color.hsvLighten;
      in
      {
        custom.colorscheme = {
          "IndentLine" = {
            fg = lighten 0.1 palette.background;
          };
          "IndentLineCurrent" = {
            fg = lighten 0.35 palette.background;
            bold = true;
          };
        };
      };
  };

}
