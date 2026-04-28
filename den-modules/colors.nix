{
  inputs,
  ...
}:
{
  den.schema.conf =
    { lib, ... }:
    {
      options.colors = {
        palette = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = inputs.nix-color-utils.lib.paletteFromNixColorsColorscheme inputs.nix-colors.colorSchemes.gruvbox-dark-medium;
        };
        colorscheme = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = inputs.nix-colors.colorSchemes.gruvbox-dark-medium;
        };
      };
    };
}
