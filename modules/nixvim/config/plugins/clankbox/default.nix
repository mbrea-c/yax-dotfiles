{ inputs, ... }:
{
  kiln.nixvim.provides.plugin-clankbox.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      # The shared MCP host plugin (github:mbrea-c/clankbox.nvim): the JSON-RPC
      # protocol, the tool registry and the stdio shim, one server per nvim.
      # Feature plugins (perijove, ...) register their tools into it at
      # runtime. This module used to vendor the plugin source; it now
      # consumes the standalone repo.
      clankbox-plugin = inputs.clankbox.packages."${pkgs.stdenv.hostPlatform.system}".clankbox;
      # The stdio shim ships inside the plugin derivation. Clients run it as
      # `nvim -l <shimPath>`; it bridges them to the nvim it was spawned from.
      shimPath = "${clankbox-plugin}/shim.lua";
    in
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "clankbox";
          url = "https://github.com/mbrea-c/clankbox.nvim";
          maintainers = [ "mbrea-c" ];
          # Generates `require('clankbox').setup(<settings>)` at startup.
          package = lib.mkOption {
            type = lib.types.package;
            default = clankbox-plugin;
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
        custom.clankbox.shimPath = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          default = shimPath;
          description = ''
            Store path of the clankbox stdio shim, for passing to an MCP client
            as `nvim -l <shimPath>`. Read by the toggleterm AI-CLI keymaps.
          '';
        };
      };

      config = {
        plugins.clankbox = {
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
