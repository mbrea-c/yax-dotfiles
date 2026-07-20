{ inputs, __findFile, ... }:
{
  kiln.ghostty = {
    includes = [
      <kiln/colors>
      <kiln/synthetic-fonts>
    ];
    homeManager =
      { config, ... }:
      let
        col = inputs.nix-color-utils.lib.fromBase16 config.kiln.staticColors.colorscheme;
      in
      {
        programs.ghostty = {
          enable = true;
          settings = {
            # Not `monospace`: ghostty does not resolve fontconfig aliases, so it
            # never finds a family by that name and silently falls back to its
            # own default instead of anything in fontconfig.xml.
            font-family = config.kiln.syntheticFonts.terminal.familyName;
            font-size = 11;
            background = "#${col.background}";
            foreground = "#${col.foreground}";
            palette = [
              "0=${col.color0}"
              "1=${col.color1}"
              "2=${col.color2}"
              "3=${col.color3}"
              "4=${col.color4}"
              "5=${col.color5}"
              "6=${col.color6}"
              "7=${col.color7}"
              "8=${col.color8}"
              "9=${col.color9}"
              "10=${col.color10}"
              "11=${col.color11}"
              "12=${col.color12}"
              "13=${col.color13}"
              "14=${col.color14}"
              "15=${col.color15}"
            ];
          };
        };
      };
  };
}
