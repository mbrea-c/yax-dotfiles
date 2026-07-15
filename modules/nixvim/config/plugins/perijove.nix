{ inputs, ... }: {
  kiln.nixvim.provides.plugin-perijove.nixvim =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    {
      imports = [
        (lib.nixvim.plugins.mkNeovimPlugin {
          name = "perijove";
          url = "https://github.com/mbrea-c/perijove.nvim";
          maintainers = [ "mbrea-c" ];
          package = lib.mkOption {
            type = lib.types.package;
            default = inputs.perijove.packages."${pkgs.stdenv.hostPlatform.system}".perijove;
          };
        })
      ];

      config = {
        plugins.perijove = {
          enable = true;
        };
      };
    };
}
