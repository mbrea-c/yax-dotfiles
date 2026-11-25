{ __findFile, ... }:
{
  kiln.alacritty = {
    includes = [ <kiln/tyrian> ];
    homeManager =
      { config, lib, ... }:
      let
        color = config.lib.tyrian.color;
        path = "${config.xdg.configHome}/alacritty/tyrian.toml";
        colors = [
          "black"
          "red"
          "green"
          "yellow"
          "blue"
          "magenta"
          "cyan"
          "white"
        ];
        ansi =
          offset:
          lib.concatStringsSep "\n" (
            lib.imap0 (i: name: ''${name} = "${color "ansi.${toString (offset + i)}"}"'') colors
          );
        esc = builtins.fromJSON ''"\u001b"'';
      in
      {
        programs.tyrian.config.targets.alacritty = {
          inherit path;
          text = ''
            [colors.primary]
            background = "${color "background"}"
            foreground = "${color "foreground"}"

            [colors.cursor]
            text = "${color "background"}"
            cursor = "${color "foreground"}"

            [colors.normal]
            ${ansi 0}

            [colors.bright]
            ${ansi 8}
          '';
        };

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
            general.import = lib.mkIf config.programs.tyrian.enable [ path ];
          };
        };
      };
  };
}
