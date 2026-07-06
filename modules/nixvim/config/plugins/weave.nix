{ inputs, ... }: {
  kiln.nixvim.provides.plugin-weave.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "weave";
          url = "https://github.com/mbrea-c/weave.nvim";
          maintainers = [ "mbrea-c" ];
          package = lib.mkOption {
            type = lib.types.package;
            default = inputs.weave.packages."${pkgs.stdenv.hostPlatform.system}".weave;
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
        plugins.weave = {
          enable = true;
          settings = {
            provider = lib.mkDefault "opencode-acp";
            # Hand every ACP provider the nvim-mcp stdio server, so the agent can
            # drive THIS editor (read buffers, exec lua, etc.) the same way the
            # toggleterm-launched CLIs do. The agent spawns `nvim -l <shim>`; the
            # shim connects back via $NVIM, which weave's ACP transport injects
            # into the agent's environment (so MCP children inherit it). Shim path
            # is the read-only option nvim-mcp exposes (same source toggleterm uses).
            mcp_servers = [
              {
                name = "nvim";
                command = "nvim";
                args = [
                  "-l"
                  config.custom.nvim-mcp.shimPath
                ];
              }
            ];
          };
        };

        keymaps = [
          {
            mode = [ "n" ];
            key = "<leader><leader><leader>";
            action = "<cmd>Weave<CR>";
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
      };
    };
}
