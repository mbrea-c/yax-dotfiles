{ inputs, ... }:
{
  kiln.nixvim.provides.colorscheme-indentmini =
    { user, ... }:
    let
      palette = user.colors.palette;
      u = inputs.nix-color-utils.lib;

      lighten = u.color.hsvLighten;
    in
    {
      nixvim = {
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
