{ inputs, ... }:
{
  kiln.nixvim.provides.colorscheme-mini =
    { user, ... }:
    let
      palette = user.colors.palette;
      u = inputs.nix-color-utils.lib;
    in
    {
      nixvim = {
        custom.colorscheme = {
          "MiniMapNormal" = {
            fg = u.color.hsvDarken 0.25 palette.foreground;
            bg = u.color.hsvDarken 0.10 palette.background;
          };
        };
      };
    };
}
