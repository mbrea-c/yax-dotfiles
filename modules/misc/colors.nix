{
  inputs,
  lib,
  ...
}:
{
  kiln.colors =
    let
      defaultColorscheme = inputs.nix-colors.colorSchemes.gruvbox-dark-medium;
      colorsModule = {
        options.kiln = lib.mkOption {
          type = lib.types.submodule {
            options.staticColors = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  colorscheme = lib.mkOption {
                    type = lib.types.attrs;
                    default = defaultColorscheme;
                  };
                  palette = lib.mkOption {
                    type = lib.types.attrs;
                    default = inputs.nix-color-utils.lib.paletteFromNixColorsColorscheme defaultColorscheme;
                  };
                };
              };
              default = { };
            };
          };
          default = { };
        };
      };
    in
    {
      nixos = colorsModule;
      homeManager = colorsModule;
      nixvim = colorsModule;
    };
}
