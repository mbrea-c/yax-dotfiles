{ inputs, __findFile, ... }:
{
  kiln.nixvim.provides.colorscheme-file-trees = {
    includes = [ <kiln/colors> ];
    nixvim =
      { config, ... }:
      let
        palette = config.kiln.staticColors.palette;
        u = inputs.nix-color-utils.lib;

        saturate = u.color.hsvSaturate;
      in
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
