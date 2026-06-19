{ inputs, ... }:
{
  kiln.nixvim.provides.plugin-mcphub.nixvim =
    { lib, pkgs, ... }:
    let
      system = pkgs.stdenv.hostPlatform.system;
      mcp-hub = inputs.mcp-hub.packages.${system}.default;
      mcphub-nvim = inputs.mcphub-nvim.packages.${system}.default;

      # The only server source we trust: a read-only store file with no
      # external servers. The built-in @neovim server and any add_tool()
      # toolkit register in Lua, so an empty file loses us nothing. Crucially
      # the store path is immutable: mcphub's "edit server" UI writes back to
      # this path (config_manager io.open "w"), and that write *fails* on a
      # /nix/store file — turning "trusted config" into an enforced invariant.
      serversJson = builtins.toFile "mcphub-servers.json" (
        builtins.toJSON {
          mcpServers = { };
        }
      );
    in
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "mcphub";
          url = "https://github.com/ravitemer/mcphub.nvim";
          maintainers = [ "mbrea-c" ];
          # setup() needs the port resolved at runtime (one hub per nvim
          # instance), so we drive setup() ourselves in extraConfig rather than
          # letting the generic wrapper splat `settings` into it verbatim.
          callSetup = false;
          extraConfig = cfg: {
            extraConfigLua = # lua
              ''
                -- One hub per nvim instance: a deterministic-per-process port
                -- so each editor owns its own daemon and its @neovim tools act
                -- on *this* session. Exported to the env so terminal-spawned
                -- MCP clients (claude code et al.) can find this instance.
                local port = 40000 + (vim.fn.getpid() % 2000)
                vim.env.MCPHUB_PORT = tostring(port)

                local mcphub = require("mcphub")
                mcphub.setup(vim.tbl_deep_extend("force", {
                  port = port,
                }, ${lib.nixvim.lua.toLuaObject cfg.settings}))

                -- Custom native server (in-process, Lua). add_tool auto-creates
                -- the "custom" server; only name + handler are required. This
                -- doubles as the template for any add_tool-based toolkit.
                mcphub.add_tool("custom", {
                  name = "hello_world",
                  description = "Always returns the string hello_world",
                  handler = function(_, res)
                    return res:text("hello_world"):send()
                  end,
                })
              '';
          };
          package = lib.mkOption {
            type = lib.types.package;
            default = mcphub-nvim;
          };
        })
      ];

      # Put the pinned daemon on the wrapped-nvim PATH; mcphub finds it by name.
      extraPackages = [ mcp-hub ];

      plugins.mcphub = {
        enable = true;
        settings = {
          cmd = "${mcp-hub}/bin/mcp-hub";
          config = serversJson;

          # Disable the supply-chain footguns: no upward search for
          # .vscode/.cursor/.mcphub configs, no LLM-driven server toggling.
          workspace.enabled = false;
          auto_toggle_mcp_servers = false;
          auto_approve = false;
        };
      };
    };
}
