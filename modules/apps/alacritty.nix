{ inputs, __findFile, ... }:
{
  kiln.alacritty = {
    includes = [ <kiln/colors> ];
    homeManager =
      { config, ... }:
      let
        col = inputs.nix-color-utils.lib.fromBase16 config.kiln.staticColors.colorscheme;
        esc = builtins.fromJSON ''"\u001b"'';
      in
      {
        programs.alacritty = {
          enable = true;
          settings = {
            # Ctrl+punctuation has no legacy byte encoding, and the handshake
            # tmux uses to request extended keys (xterm modifyOtherKeys) is the
            # one protocol alacritty doesn't speak (it only knows kitty's).
            # Emit the kitty CSI-u code ourselves; tmux and nvim both parse it
            # unconditionally on input. 46 = codepoint of '.', 5 = Ctrl.
            keyboard.bindings = [
              {
                key = ".";
                mods = "Control";
                chars = "${esc}[46;5u";
              }
            ];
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
