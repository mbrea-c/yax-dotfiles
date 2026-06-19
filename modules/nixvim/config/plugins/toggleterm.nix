{
  kiln.nixvim.provides.plugin-toggleterm.nixvim = {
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
        -- terminals inherit nvim's env, so MCPHUB_PORT (set by mcphub) is
        -- present here but absent in shells started outside nvim.
        local __ai_terms = {}
        function _G.toggle_ai_term(name, spec)
          if not __ai_terms[name] then
            local Terminal = require("toggleterm.terminal").Terminal
            -- Inherit toggleterm's configured direction (a split); callers can
            -- still override per-term via spec.
            __ai_terms[name] = Terminal:new(vim.tbl_extend("force", {
              hidden = true,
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
              local port = vim.env.MCPHUB_PORT
              -- Inline, session-only MCP config. No --strict-mcp-config: this
              -- merges the nvim hub *on top of* the global config rather than
              -- replacing it. mcp-hub serves its endpoint over SSE (GET /mcp +
              -- POST /messages), not streamable-http, so type must be "sse".
              local mcp = vim.fn.json_encode({
                mcpServers = {
                  nvim = { type = "sse", url = "http://localhost:" .. port .. "/mcp" },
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
              local port = vim.env.MCPHUB_PORT
              -- opencode has no MCP launch flag, so inject via its config env
              -- var on the spawned process only.
              local cfg = vim.fn.json_encode({
                mcp = {
                  nvim = { type = "remote", url = "http://localhost:" .. port .. "/mcp", enabled = true },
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
