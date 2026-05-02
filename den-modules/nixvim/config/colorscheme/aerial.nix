{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-aerial = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;
      in
      {
        custom.colorscheme = {
          "AerialLine" = {
            fg = u.color.hsvSaturate 0.2 palette.blue;
            bold = true;
          };
          "AerialFunctionIcon" = {
            fg = u.color.hsvDarken 0.1 palette.magenta;
          };
          "AerialStructIcon" = {
            fg = u.color.hsvDarken 0.1 palette.red;
          };
          "AerialClassIcon" = {
            fg = u.color.hsvDarken 0.1 palette.green;
          };
        };
      };
  };

}
