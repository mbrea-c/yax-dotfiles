{ inputs, ... }:
{
  kiln.nixvim.provides.colorscheme-aerial =
    { user, ... }:
    let
      palette = user.colors.palette;
      u = inputs.nix-color-utils.lib;
    in
    {
      nixvim = {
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
