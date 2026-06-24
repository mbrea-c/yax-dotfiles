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
          };
        })
      ];

      config = {
        plugins.agentic = {
          enable = true;
        };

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
