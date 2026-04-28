{ ... }:
{
  den.lib.lua = {
    fns = {
      is_in = # lua
        ''
          function(value, list)
            for _, val in ipairs(list) do
              if val == value then
                return true
              end
            end
            return false
          end
        '';
      lspFormatFiltered =
        ignoredServers: # lua
        ''
          function(bufnr)
            local ignore_formatting = ${ignoredServers}
            vim.lsp.buf.format({
              filter = function(client)
                return not vim.tbl_contains(ignore_formatting, client.name)
              end,
              bufnr = bufnr,
              timeout_ms = 20000,
            })
          end
        '';
    };
  };
}
