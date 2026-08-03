{
  kiln.nixvim.provides.plugin-gitcheck.nixvim =
    {
      lib,
      pkgs,
      ...
    }:
    let
      gitcheck-plugin = pkgs.vimUtils.buildVimPlugin {
        name = "gitcheck-nvim";
        src = ./src;
        doCheck = false;
      };
    in
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "gitcheck";
          url = "https://github.com/mbrea-c/gitcheck.nvim";
          maintainers = [ "mbrea-c" ];
          package = lib.mkOption {
            type = lib.types.package;
            default = gitcheck-plugin;
          };
          settingsOptions = { };
        })
      ];

      config = {
        plugins.gitcheck = {
          enable = true;
        };

        keymaps = [
          {
            mode = [ "n" ];
            key = ";gct";
            action.__raw = ''function() require("gitcheck").toggle() end'';
            options.desc = "Gitcheck: toggle";
          }
          {
            mode = [ "n" ];
            key = ";gcb";
            action.__raw = ''function() require("gitcheck").pick_revs() end'';
            options.desc = "Gitcheck: pick base revs";
          }
        ];
      };
    };
}
