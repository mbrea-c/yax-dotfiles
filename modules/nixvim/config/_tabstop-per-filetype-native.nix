# Nix expressions used by tabstop-per-filetype.yax.
{
  "__raw" = tabstop: /* lua */ ''
                function() 
                  vim.opt_local.tabstop = ${toString tabstop} 
                end
              '';
  "autoGroups" = augroup: {
          "${augroup}" = {
            clear = true;
          };
        };
}
