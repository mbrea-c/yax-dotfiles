# Nix expressions used by alacritty.yax.
{
  "path" = config: "${config.xdg.configHome}/alacritty/tyrian.toml";
  "ansi" = color: offset: i: name: ''${name} = "${color "ansi.${toString (offset + i)}"}"'';
  "esc" = ''"\u001b"'';
  "text" = color: ansi: ''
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
  "chars" = esc: "${esc}[46;5u";
}
