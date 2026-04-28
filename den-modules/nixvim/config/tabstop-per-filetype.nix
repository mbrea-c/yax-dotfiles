{ lib, ... }:
{
  kiln.nixvim.provides.tabstop-per-filetype = {
    nixvim =
      let
        augroup = "TabstopForFiletypes";
        setTabstopForFiletypes =
          {
            filetypes,
          }:
          lib.attrsets.mapAttrsToList (lang: tabstop: {
            group = augroup;
            event = "Filetype";
            callback = {
              __raw = ''
                function() 
                  vim.opt_local.tabstop = ${toString tabstop} 
                end
              '';
            };
            pattern = [ lang ];
          }) filetypes;
      in
      {
        autoCmd = setTabstopForFiletypes {
          filetypes = {
            java = 4;
            solidity = 4;
            html = 2;
            javascript = 2;
            javascriptreact = 2;
            typescript = 2;
            json = 2;
            python = 2;
            lua = 2;
            agda = 2;
            markdown = 2;
            latex = 2;
            c = 4;
            cpp = 4;
            nix = 2;
          };
        };

        autoGroups = {
          "${augroup}" = {
            clear = true;
          };
        };
      };
  };
}
