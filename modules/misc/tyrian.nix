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
      optionalLimit =
        type: description:
        lib.mkOption {
          type = lib.types.nullOr type;
          default = null;
          inherit description;
        };
      anchorLimits = lib.types.submodule {
        options = {
          hue = optionalLimit (lib.types.numbers.between 0 180) "Maximum hue shift in degrees.";
          chroma = optionalLimit (lib.types.either (lib.types.numbers.between 0 0.4) (lib.types.strMatching "(100([.]0+)?|[0-9]?[0-9]([.][0-9]+)?)%")) "Maximum OKLCH chroma shift, absolute or a percentage of the anchor's chroma.";
          lightness = optionalLimit (lib.types.numbers.between 0 1) "Maximum OKLCH lightness shift.";
        };
      };
    in
    {
      options.kiln.tyrian.defaultPalette = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
        description = "Default Tyrian palette JSON used until a palette is selected.";
      };

      options.kiln.tyrian.defaultScheme = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "catppuccin-frappe";
        description = "Named default scheme, taking precedence over the default palette file.";
      };

      options.kiln.tyrian.palettes = lib.mkOption {
        type = lib.types.attrsOf (lib.types.submodule {
          freeformType = (pkgs.formats.json { }).type;
          options.seeds = lib.mkOption {
            type = lib.types.nonEmptyListOf (lib.types.strMatching "#?[[:xdigit:]]{6}");
            description = "Ordered seed colors. The first sets the desktop tint.";
          };
        });
        default = { };
        description = "Named partial palettes with optional terminal and desktop color overrides.";
      };

      options.kiln.tyrian.followWallpaper = lib.mkEnableOption "following Caelestia's wallpaper by default";

      options.kiln.tyrian.paletteLimits = lib.mkOption {
        type = lib.types.submodule {
          options = lib.genAttrs [ "ansi" "background" "foreground" ] (
            role: optionalLimit anchorLimits "Anchor limits for ${role} colors."
          );
        };
        default = { };
        description = "Overrides for Tyrian's built-in palette generation limits.";
        example = {
          ansi.chroma = "55%";
        };
      };

      config = {
        home.packages = [
          packages.tyrian
          packages.tyrian-ui
        ];
        xdg.configFile."tyrian/config.json".text = builtins.toJSON {
          inherit (config.kiln.tyrian) followWallpaper palettes defaultScheme;
          paletteLimits = lib.filterAttrsRecursive (_: value: value != null) config.kiln.tyrian.paletteLimits;
        };
        xdg.configFile."tyrian/default.json" = lib.mkIf (config.kiln.tyrian.defaultPalette != null) {
          source = config.kiln.tyrian.defaultPalette;
        };
      };
    };
}
