{
  kiln.nixvim.provides.plugin-neominimap.nixvim =
    { lib, pkgs, ... }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "neominimap";
          url = "https://github.com/Isrothy/neominimap.nvim";
          maintainers = [ "mbrea-c" ];
          # neominimap reads vim.g.neominimap at load time rather than
          # exposing a setup() function, so route settings to globals.
          callSetup = false;
          extraConfig = cfg: {
            globals.neominimap = cfg.settings;
          };
          package = lib.mkOption {
            type = lib.types.package;
            default = pkgs.vimUtils.buildVimPlugin {
              name = "neominimap.nvim";
              src = pkgs.fetchFromGitHub {
                owner = "Isrothy";
                repo = "neominimap.nvim";
                rev = "v3.16.0";
                hash = "sha256-EcV/mdleyopQsJ/t/Whl6Yf/2ORb9rnhHuc2Ue1E1Bw=";
              };
            };
          };
        })
      ];

      plugins = {
        neominimap = {
          enable = true;
          settings = {
            auto_enable = true;
            layout = "float";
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
