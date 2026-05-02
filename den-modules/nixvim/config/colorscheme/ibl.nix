{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-ibl = {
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
          "IblIndent" = {
            fg = lighten 0.1 palette.background;
          };
          "IblScope" = {
            fg = lighten 0.25 palette.background;
            bold = true;
          };
        };
      };
  };
}
