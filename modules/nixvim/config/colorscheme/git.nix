{ __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-git = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
      in
      {
        custom.colorscheme = {
          "Changed" = {
            fg = palette.yellow;
          };
          "GitSignsCurrentLineBlame" = {
            fg = palette.color8;
          };
        };
      };
  };
}
