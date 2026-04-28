{ inputs, ... }:
{
  kiln.nixvim.provides.colorscheme-file-trees =
    { user, ... }:
    let
      palette = user.colors.palette;
      u = inputs.nix-color-utils.lib;

      saturate = u.color.hsvSaturate;
    in
    {
      nixvim =
        { config, ... }:
        {
          custom.colorscheme = {
            "Directory" = {
              fg = saturate 0.2 palette.blue;
              bold = true;
            };
            "NeoTreeDirectoryIcon" = {
              link = "Directory";
            };
            "NeoTreeDirectoryName" = {
              link = "Directory";
            };

            # nvim-tree
            "NvimTreeOpenedHL" = {
              underdashed = true;
            };
            "NvimTreeIndentMarker" = {
              fg = config.custom.colorscheme.Directory.fg;
            };
            "NvimTreeFolderIcon" = {
              fg = config.custom.colorscheme.Directory.fg;
            };
            "NvimTreeSpecialFile" = {
              fg = palette.yellow;
            };
            "NvimTreeExecFile" = {
              fg = palette.green;
            };
            "NvimTreeImageFile" = {
              fg = palette.color5;
            };
          };
        };
    };
}
