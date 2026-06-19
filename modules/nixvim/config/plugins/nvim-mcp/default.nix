{
  kiln.nixvim.provides.plugin-nvim-mcp.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      nvim-mcp-plugin = pkgs.vimUtils.buildVimPlugin {
        name = "nvim-mcp";
        src = ./src;
        # shim.lua is a standalone `nvim -l` script (connects to $NVIM at load),
        # not a require()-able module, so exclude it from the require-check.
        nvimSkipModule = [ "shim" ];
      };
      # The stdio shim ships inside the plugin derivation. Clients run it as
      # `nvim -l <shimPath>`; it bridges them to the nvim it was spawned from.
      shimPath = "${nvim-mcp-plugin}/shim.lua";
    in
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "nvim-mcp";
          url = "https://github.com/mbrea-c/nix-dotfiles";
          maintainers = [ "mbrea-c" ];
          # Generates `require('nvim-mcp').setup(<settings>)` at startup.
          package = lib.mkOption {
            type = lib.types.package;
            default = nvim-mcp-plugin;
          };
          settingsOptions = {
            tools = lib.mkOption {
              type = with lib.types; attrsOf bool;
              default = { };
              description = "Which built-in tools to register (e.g. { exec_lua = true; }).";
            };
          };
        })
      ];

      options = {
        custom.nvim-mcp.shimPath = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = shimPath;
          description = ''
            Store path of the nvim-mcp stdio shim, for passing to an MCP client
            as `nvim -l <shimPath>`. Read by the toggleterm AI-CLI keymaps.
          '';
        };
      };

      config = {
        plugins.nvim-mcp = {
          enable = true;
          settings.tools = {
            hello_world = true;
            # SECURITY: arbitrary Lua execution in this nvim. Enabled by choice.
            exec_lua = true;
          };
        };
      };
    };
}
