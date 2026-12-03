# Nix expressions used by highlight-under-cursor.yax.
{
  "__raw" = /* lua */ ''
                  function(ev) 
                    local clients = vim.lsp.get_clients({ bufnr = ev.buf })
                    local can_highlight = false

                    for _, client in ipairs(clients) do
                      if client.supports_method("textDocument/documentHighlight") then
                        can_highlight = true
                      end
                    end

                    if can_highlight then
                      vim.lsp.buf.document_highlight()
                    end
                  end
                '';
  "__raw2" = /* lua */ ''
                  function(ev) 
                    local clients = vim.lsp.get_clients({ bufnr = ev.buf })
                    local can_highlight = false

                    for _, client in ipairs(clients) do
                      if client.supports_method("textDocument/documentHighlight") then
                        can_highlight = true
                      end
                    end

                    if can_highlight then
                      vim.lsp.buf.clear_references()
                    end
                  end
                '';
  "autoGroups" = augroup: {
          "${augroup}" = {
            clear = true;
          };
        };
}
