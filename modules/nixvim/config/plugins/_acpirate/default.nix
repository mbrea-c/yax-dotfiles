{
  kiln.nixvim.provides.plugin-nvim-mcp.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "agentic";
          url = "https://github.com/mbrea-c/nix-dotfiles";
          maintainers = [ "mbrea-c" ];
          # Generates `require('nvim-mcp').setup(<settings>)` at startup.
          package = lib.mkOption {
            type = lib.types.package;
            default = pkgs.vimUtils.buildVimPlugin {
              name = "agentic";
              src = ./src;
            };
          };
        })
      ];

      config = {
        plugins.agentic = {
          enable = true;
        };
      };
    };
}
