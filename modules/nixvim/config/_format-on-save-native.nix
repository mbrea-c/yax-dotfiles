# Nix expressions used by format-on-save.yax.
{
  "__raw" = augroupFormatter: filetype: /* lua */ ''
              function(ev) 
                local augroup = vim.api.nvim_create_augroup("${augroupFormatter}${filetype}" .. ev.buf, { clear = true })
                vim.api.nvim_create_autocmd("BufWritePre", {
                  group = augroup,
                  buffer = ev.buf,
                  callback = function()
                    require("manulib").filtered_format()
                  end,
                })
              end
            '';
  "autoGroups" = augroupEnabler: augroupFormatter: {
          "${augroupEnabler}" = {
            clear = true;
          };
          "${augroupFormatter}" = {
            clear = true;
          };
        };
}
