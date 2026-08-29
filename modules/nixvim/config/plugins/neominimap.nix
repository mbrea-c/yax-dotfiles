{ inputs, ... }:
{
  kiln.nixvim.provides.plugin-neominimap.nixvim =
    { lib, pkgs, ... }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "neominimap";
          url = "https://github.com/mbrea-c/neominimap.nvim";
          maintainers = [ "mbrea-c" ];
          # neominimap reads vim.g.neominimap at load time rather than
          # exposing a setup() function, so route settings to globals.
          callSetup = false;
          extraConfig = cfg: {
            globals.neominimap = cfg.settings;
          };
          package = lib.mkOption {
            type = lib.types.package;
            default = inputs.neominimap.packages."${pkgs.stdenv.hostPlatform.system}".neominimap;
          };
        })
      ];

      plugins = {
        neominimap = {
          enable = true;
          settings = {
            auto_enable = true;
            layout = "float";
            # Hide the minimap on a narrow screen. win_filter is re-evaluated
            # on every WinResized, so it comes back when the terminal widens.
            win_filter.__raw = ''
              function()
                return vim.o.columns >= 100
              end
            '';
          };
        };
      };

      # Upstream recommends `wrap = false` (already global) and
      # `sidescrolloff = 36` for the float layout. The latter conflicts with
      # the user's preferred 5; left as-is rather than overriding globally.

      keymaps = [
        {
          action = "<cmd>Neominimap toggle<CR>";
          key = "<leader>m";
        }
      ];
    };
}
