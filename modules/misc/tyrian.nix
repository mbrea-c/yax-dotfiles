{ inputs, ... }:
{
  kiln.tyrian.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      packages = inputs.self.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      options.kiln.tyrian.defaultPalette = lib.mkOption {
        type = lib.types.path;
        default = ../../packages/tyrian/gruvbox.json;
        description = "Default Tyrian palette JSON used until a palette is selected.";
      };

      options.kiln.tyrian.followWallpaper = lib.mkEnableOption "following Caelestia's wallpaper by default";

      config = {
        home.packages = [
          packages.tyrian
          packages.tyrian-ui
        ];
        xdg.configFile."tyrian/config.json".text = builtins.toJSON {
          inherit (config.kiln.tyrian) followWallpaper;
        };
        xdg.configFile."tyrian/default.json".source = config.kiln.tyrian.defaultPalette;
      };
    };
}
