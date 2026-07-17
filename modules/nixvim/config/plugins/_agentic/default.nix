{
  kiln.nixvim.provides.plugin-agentic.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      # Agentic.nvim, vendored into this repo (a hard fork of
      # carlos-algms/agentic.nvim, MIT — see src/LICENSE.txt). nui.nvim and
      # nui-components.nvim are flattened into src/lua (lua/nui, lua/nui-components,
      # each MIT — see their LICENSE files) so the whole UI is one plugin we can
      # adapt in place. The reactive (nui-components) UI lives under
      # lua/agentic/reactive.
      #
      # Local patches to the vendored libs (search "LOCAL ADAPTATION"):
      #   - lua/nui-components/component/size.lua: honour a leaf component's
      #     fixed `size` over its content height (upstream ignored `size` when
      #     a component reported a content layout, collapsing fixed-size boxes).
      #   - lua/nui-components/paragraph.lua: (1) truncate the buffer to the
      #     rendered line count on update (upstream wrote lines by index but
      #     never shrank the buffer, leaving stale trailing lines when content
      #     got shorter); (2) minimal update — only rewrite a line when its
      #     content (or highlighting) changed, so stable lines keep their text +
      #     extmarks and the whole buffer isn't churned every ~40ms streaming
      #     render (this is also what lets markdown highlight extmarks persist on
      #     unchanged lines, so the markdown pass stays viewport-bounded); (3) a
      #     `fill` prop (default true) — when false, left-aligned lines aren't
      #     right-padded with trailing spaces to the window width. on_update does
      #     NOT re-run on a pure resize, so that padding goes stale and, with
      #     `wrap`, wraps into blank rows when the window shrinks (the resize
      #     corruption). The transcript bg is painted by winhighlight, not
      #     padding, so fill=false is purely beneficial there.
      #   - lua/nui-components/component/init.lua + lua/nui/layout/init.lua: lower
      #     the panel's float zindex (30 / 29) so transient popups like
      #     vim.ui.select render above it (upstream's 100 was >= snacks' picker
      #     `max`, so the picker stayed at 50 and hid behind the panel).
      agentic-plugin = pkgs.vimUtils.buildVimPlugin {
        name = "agentic-nvim";
        src = ./src;
        # The require-check tries to require() every module. Many agentic + nui
        # modules touch editor state at load or assume a configured runtime, and
        # this is a large vendored tree, so the load-time check is not meaningful
        # here — disable it rather than enumerate skips.
        doCheck = false;
      };
    in
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "agentic";
          url = "https://github.com/carlos-algms/agentic.nvim";
          maintainers = [ "mbrea-c" ];
          # Generates `require('agentic').setup(<settings>)` at startup.
          package = lib.mkOption {
            type = lib.types.package;
            default = agentic-plugin;
          };
          settingsOptions = {
            provider = lib.mkOption {
              type = with lib.types; nullOr str;
              default = null;
              description = "Default ACP provider (e.g. \"kiro-acp\").";
            };
            # MCP servers handed to EVERY ACP provider at session creation
            # (session/new mcpServers), unless a provider sets its own. The agent
            # spawns/connects these subprocesses — this is not nvim's own MCP
            # connection. Each entry: { name, command, args, env=[{name,value}] }.
            mcp_servers = lib.mkOption {
              type =
                with lib.types;
                listOf (submodule {
                  options = {
                    name = lib.mkOption { type = str; };
                    command = lib.mkOption { type = str; };
                    args = lib.mkOption {
                      type = listOf str;
                      default = [ ];
                    };
                    env = lib.mkOption {
                      type = listOf (submodule {
                        options = {
                          name = lib.mkOption { type = str; };
                          value = lib.mkOption { type = str; };
                        };
                      });
                      default = [ ];
                    };
                  };
                });
              default = [ ];
              description = "MCP servers handed to ACP providers (agent spawns them).";
            };
          };
        })
      ];

      config = {
        plugins.agentic = {
          enable = true;
          settings = {
            provider = lib.mkDefault "opencode-acp";
            # Hand every ACP provider the clankbox stdio server, so the agent can
            # drive THIS editor (read buffers, exec lua, etc.) the same way the
            # toggleterm-launched CLIs do. The agent spawns `nvim -l <shim>`; the
            # shim connects back via $NVIM, which agentic's ACP transport injects
            # into the agent's environment (so MCP children inherit it). Shim path
            # is the read-only option clankbox exposes (same source toggleterm uses).
            mcp_servers = [
              {
                name = "nvim";
                command = "nvim";
                args = [
                  "-l"
                  config.custom.clankbox.shimPath
                ];
              }
            ];
          };
        };

        keymaps = [
          {
            mode = [ "n" ];
            key = "<leader><leader>c";
            action = "<cmd>AgenticReactiveToggle<CR>";
            options = {
              desc = "Toggle chat";
            };
          }
        ];
        custom.which-key.spec = [
          {
            __unkeyed-1 = "<leader><leader>";
            desc = "✨AI slop✨";
          }
        ];

        # The reactive (nui-components) UI is a separate experimental entry point;
        # register its :AgenticReactive* user commands at startup. Guarded so a
        # load error never breaks the rest of the nvim config.
        extraConfigLua = ''
          pcall(function()
            require("agentic.reactive").setup()
          end)
        '';
      };
    };
}
