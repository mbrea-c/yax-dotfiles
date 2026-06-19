{
  kiln.nixvim.provides.plugin-toggleterm.nixvim =
    { config, ... }:
    {
      plugins = {
        toggleterm = {
          enable = true;
          settings = {
            shade_terminals = false;
          };
        };
      };

      extraConfigLua = # lua
        ''
          -- Toggle a named, persistent AI-CLI terminal. The cmd runs once on
          -- first open; later toggles just show/hide the same session. Spawned
          -- terminals inherit nvim's env, so $NVIM points at this instance and
          -- the nvim-mcp shim targets the right editor automatically.
          local __ai_terms = {}
          function _G.toggle_ai_term(name, spec)
            if not __ai_terms[name] then
              local Terminal = require("toggleterm.terminal").Terminal
              -- Inherit toggleterm's configured direction (a split); callers can
              -- still override per-term via spec.
              __ai_terms[name] = Terminal:new(vim.tbl_extend("force", {
                hidden = false,
                close_on_exit = false,
              }, spec))
            end
            __ai_terms[name]:toggle()
          end
        '';

      keymaps = [
        {
          key = "<C-t>";
          action = "<cmd>ToggleTerm<CR>";
          mode = [
            "n"
            "t"
          ];
        }
        {
          key = "<leader>tt";
          action = "<cmd>ToggleTerm<CR>";
          mode = [ "n" ];
        }
        {
          key = "<leader>tn";
          action.__raw = ''
            function()
              vim.ui.input({ prompt = "Term name: "}, function(input)
                vim.cmd("TermNew name=" .. input)
              end)
            end
          '';
          mode = [ "n" ];
        }
        {
          key = "<leader>ts";
          action = "<cmd>TermSelect<CR>";
          mode = [ "n" ];
        }
        {
          key = "<leader>tc";
          action.__raw = # lua
            ''
              function()
                -- Inline, session-only MCP config. No --strict-mcp-config: merges
                -- the nvim-mcp server on top of the global config. stdio shim
                -- targets *this* nvim via $NVIM (inherited by the terminal child).
                local mcp = vim.fn.json_encode({
                  mcpServers = {
                    nvim = { type = "stdio", command = "nvim", args = { "-l", "${config.custom.nvim-mcp.shimPath}" } },
                  },
                })
                _G.toggle_ai_term("claude", {
                  cmd = "claude --mcp-config " .. vim.fn.shellescape(mcp),
                })
              end
            '';
          mode = [ "n" ];
          options.desc = "Claude Code (nvim MCP)";
        }
        {
          key = "<leader>to";
          action.__raw = # lua
            ''
              function()
                -- opencode has no MCP launch flag, so inject via its config env
                -- var on the spawned process only. type "local" = stdio server.
                local cfg = vim.fn.json_encode({
                  mcp = {
                    nvim = {
                      type = "local",
                      command = { "nvim", "-l", "${config.custom.nvim-mcp.shimPath}" },
                      enabled = true,
                    },
                  },
                })
                _G.toggle_ai_term("opencode", {
                  cmd = "opencode",
                  env = { OPENCODE_CONFIG_CONTENT = cfg },
                })
              end
            '';
          mode = [ "n" ];
          options.desc = "opencode (nvim MCP)";
        }
      ];
      custom.which-key.spec = [
        {
          __unkeyed-1 = "<leader>t";
          desc = "Terminal management";
        }
      ];
    };
}
