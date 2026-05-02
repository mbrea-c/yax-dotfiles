{ inputs, lib, ... }:
{
  kiln.nixvim.provides.colorscheme = {
    nixvim =
      {
        config,
        ...
      }:
      {
        options = {
          custom = {
            colorscheme =
              with lib;
              mkOption {
                type = types.attrsOf types.anything;
                default = { };
                description = "Configure a custom colorscheme";
              };
          };
        };

        config = {
          highlightOverride = inputs.nix-color-utils.lib.compileNeovimColors config.custom.colorscheme;
        };
      };
  };
}
