{
  kiln.nixvim.provides.highlight-under-cursor = {
    nixvim =
      let
        augroup = "HighlightSymbolUnderCursor";
      in
      {
        autoCmd = [
          {
            # TODO: should this be per-buffer?
            group = augroup;
            event = [
              "CursorHold"
              "CursorHoldI"
            ];
            callback = {
              __raw = # lua
                ''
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
            };
          }
          {
            # TODO: should this be per-buffer?
            group = augroup;
            event = [ "CursorMoved" ];
            callback = {
              __raw = # lua
                ''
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
            };
          }
        ];

        autoGroups = {
          "${augroup}" = {
            clear = true;
          };
        };
      };
  };
}
