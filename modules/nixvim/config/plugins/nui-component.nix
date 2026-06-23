{
  kiln.nixvim.provides.plugin-neominimap.nixvim =
    { lib, pkgs, ... }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "nui-components";
          url = "https://github.com/grapp-dev/nui-components.nvim";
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
              name = "nui-components.nvim";
              src = pkgs.fetchFromGitHub {
                owner = "grapp-dev";
                repo = "nui-components.nvim";
                rev = "1654dd709f13874089eefc80d82e0eb667f7fdfb";
                hash = "sha256-j48NHIkLWxzrmahkR0FUBzvUXs2VeodnYa6z000sySA=";
              };
            };
          };
        })
      ];

      plugins = {
        nui-components = {
          enable = true;
        };
      };
    };
}
