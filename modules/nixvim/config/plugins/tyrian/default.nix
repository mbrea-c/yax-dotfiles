{ inputs, ... }:
{
  kiln.nixvim.provides.plugin-tyrian.nixvim =
    { lib, pkgs, ... }:
    let
      tyrian = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.tyrian;
    in
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "tyrian";
          url = "https://github.com/mbrea-c/nix-dotfiles/tree/master/modules/nixvim/config/plugins/tyrian";
          maintainers = [ "mbrea-c" ];
          package = lib.mkOption {
            type = lib.types.package;
            default = pkgs.vimUtils.buildVimPlugin {
              name = "tyrian-nvim";
              src = ./src;
            };
          };
        })
      ];

      plugins.tyrian = {
        enable = true;
        settings.command = lib.getExe tyrian;
      };
      extraPackages = [ tyrian ];
      colorscheme = "tyrian";
    };
}
