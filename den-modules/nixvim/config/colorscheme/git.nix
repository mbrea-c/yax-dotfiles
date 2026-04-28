{ inputs, ... }:
{
  kiln.nixvim.provides.colorscheme-git =
    { user, ... }:
    let
      palette = user.colors.palette;
      u = inputs.nix-color-utils.lib;
    in
    {
      nixvim = {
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
