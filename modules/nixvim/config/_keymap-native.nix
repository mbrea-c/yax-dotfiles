# Nix expressions used by keymap.yax.
{
  "__raw" = /* lua */ ''require("manulib").filtered_format'';
  "__raw2" = config: lib: /* lua */ ''
              function()
                vim.lsp.buf.hover({
                  border = ${lib.nixvim.lua.toLuaObject config.nixvim-conf.border}
                })
              end
            '';
  "__raw3" = /* lua */ ''
              function()
                local current_config = vim.diagnostic.config()
                local new_lines = nil
                if current_config.virtual_lines == nil or current_config.virtual_lines == false then
                  new_lines = true
                else
                  new_lines = false
                end
                vim.diagnostic.config({virtual_lines = new_lines})
              end
            '';
  "__raw4" = /* lua */ ''
              function() 
                vim.lsp.inlay_hint.enable(
                  not vim.lsp.inlay_hint.is_enabled()
                ) 
              end
            '';
  "__raw5" = /* lua */ ''
              function()
                vim.ui.input({prompt = "Commit hash:"}, function(input)
                  vim.cmd("DiffviewOpen " .. input .. "^!")
                end)
              end
            '';
  "action" = ''"+p'';
}
