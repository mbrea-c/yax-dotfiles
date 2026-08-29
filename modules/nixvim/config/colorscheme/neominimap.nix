{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-neominimap = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;
      in
      {
        custom.colorscheme = {
          # The minimap window maps Normal to this group; the darkened bg is
          # what visually separates it from the code, same 0.10 step as the
          # other floats (NormalFloat, LineNr).
          "NeominimapBackground" = {
            bg = u.color.hsvDarken 0.10 palette.background;
          };
          "NeominimapBorder" = {
            link = "FloatBorder";
          };
        };
      };
  };
}
