{ inputs, ... }:
{
  kiln.nixvim.provides.colorscheme-ibl =
    { user, ... }:
    let
      palette = user.colors.palette;
      u = inputs.nix-color-utils.lib;

      lighten = u.color.hsvLighten;
    in
    {
      nixvim = {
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
