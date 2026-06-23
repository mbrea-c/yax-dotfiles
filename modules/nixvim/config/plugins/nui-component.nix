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
                hash = "sha256-dq/HZ2EEbGu4uHEJQ4tJPSgIn72wga6Bf3ku3XvjKkY=";
              };
              nvimSkipModule = [
                "nui-components.animated-text"
                "nui-components.box"
                "nui-components.buffer"
                "nui-components.button"
                "nui-components.checkbox"
                "nui-components.columns"
                "nui-components.component.init"
                "nui-components.form"
                "nui-components.gap"
                "nui-components"
                "nui-components.paragraph"
                "nui-components.prompt"
                "nui-components.renderer"
                "nui-components.rows"
                "nui-components.select"
                "nui-components.spinner"
                "nui-components.tab"
                "nui-components.tabs"
                "nui-components.text-input"
                "nui-components.tree"
              ];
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
