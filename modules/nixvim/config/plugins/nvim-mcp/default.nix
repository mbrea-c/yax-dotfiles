{
  kiln.nixvim.provides.plugin-nvim-mcp.nixvim =
    { lib, ... }:
    {
      options = {
        custom.nvim-mcp.shimPath = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          description = ''
            Store path of the nvim-mcp stdio shim. Pass to an MCP client as
            `nvim -l <shimPath>`; it bridges the client to the nvim it was
            spawned from (via $NVIM). Read by the toggleterm AI-CLI keymaps.
          '';
        };
      };

      config = {
        # Drop the registry + tool modules into the runtime so they're
        # require-able both in this nvim and by the shim (over RPC).
        extraFiles = {
          "lua/nvim-mcp/init.lua".source = ./lua/nvim-mcp/init.lua;
          "lua/nvim-mcp/tools/hello.lua".source = ./lua/nvim-mcp/tools/hello.lua;
        };

        # Register tools at startup. Each require() runs that module's
        # register_tool() calls against the singleton registry.
        extraConfigLua = # lua
          ''
            require("nvim-mcp.tools.hello")
          '';

        # toString coerces the .lua file into a standalone store path with no
        # builder — buildable cross-platform, same as the servers.json trick.
        custom.nvim-mcp.shimPath = toString ./shim.lua;
      };
    };
}
