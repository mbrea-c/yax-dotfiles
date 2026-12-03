# Nix expressions used by nixvim-config.yax.
{
  "extraConfigLuaPre" = config: lib: /* lua */ ''
          vim.lsp.handlers["textDocument/hover"] = vim.lsp.with(vim.lsp.handlers.hover, {border = ${lib.nixvim.lua.toLuaObject config.nixvim-conf.border}})
          vim.lsp.handlers["textDocument/signatureHelp"] = vim.lsp.with(vim.lsp.handlers.signature_help, {border = ${lib.nixvim.lua.toLuaObject config.nixvim-conf.border}})

          vim.g.neovide_floating_blur_amount_x = 5.0
          vim.g.neovide_floating_blur_amount_y = 5.0
        '';
  "text" = config: lib: /* lua */ ''
              local M = {}
              M.ignored_servers = ${lib.nixvim.lua.toLuaObject config.nixvim-conf.lsp-format-filter}
              return M
            '';
}
