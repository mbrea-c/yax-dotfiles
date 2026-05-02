{ inputs, __findFile, ... }:
{
  kiln.alacritty = {
    includes = [ <kiln/colors> ];
    homeManager =
      { config, ... }:
      let
        col = inputs.nix-color-utils.lib.fromBase16 config.kiln.staticColors.colorscheme;
      in
      {
        programs.alacritty = {
          enable = true;
          settings = {
            font = {
              size = 11;
              bold.style = "Extrabold";
              bold_italic.style = "Extrabold Italic";
              italic.style = "Italic";
            };
            colors = {
              primary = {
                foreground = "#${col.foreground}";
                background = "#${col.background}";
              };
              cursor = {
                text = "#${col.background}";
                background = "#${col.foreground}";
              };
              normal = {
                black = "#${col.black}";
                red = "#${col.red}";
                green = "#${col.green}";
                yellow = "#${col.yellow}";
                blue = "#${col.blue}";
                magenta = "#${col.magenta}";
                cyan = "#${col.cyan}";
                white = "#${col.white}";
              };
              bright = {
                black = "#${col.color8}";
                red = "#${col.color9}";
                green = "#${col.color10}";
                yellow = "#${col.color11}";
                blue = "#${col.color12}";
                magenta = "#${col.color13}";
                cyan = "#${col.color14}";
                white = "#${col.color15}";
              };
            };
          };
        };
      };
  };
}
