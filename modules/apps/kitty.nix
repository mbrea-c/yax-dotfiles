{
  inputs,
  __findFile,
  ...
}:
{
  kiln.kitty = {
    includes = [ <kiln/colors> ];
    homeManager =
      { config, ... }:
      let
        cu = inputs.nix-color-utils.lib.color;
        palette = config.kiln.staticColors.palette;
      in
      {
        programs.kitty = {
          enable = true;
          extraConfig = ''
            # Name the styled faces explicitly: kitty's `auto` bold/italic
            # derivation misfires on Iosevka's many-axis family and falls back to
            # Regular (no italic). The family=monospace form keeps the fontconfig
            # indirection while forcing the right style.
            font_family      family='Iosevka Slab' postscript_name=Iosevka
            bold_font        family=Iosevka style=Extrabold
            italic_font      family='Iosevka Slab' style='Light Italic'
            bold_italic_font family=Iosevka style='Extrabold Italic'
            confirm_os_window_close 2
            placement_strategy top-left

            # Mappings
            clear_all_shortcuts yes
            map ctrl+shift+v paste_from_clipboard
            map cmd+V paste_from_clipboard
            map ctrl+shift+c copy_to_clipboard
            map cmd+c copy_to_clipboard

            map ctrl+shift+equal change_font_size all +1.0
            map ctrl+shift+plus change_font_size all +1.0
            map cmd+equal change_font_size all +1.0
            map cmd+plus change_font_size all +1.0

            map ctrl+shift+minus change_font_size all -1.0
            map cmd+minus change_font_size all -2.0

            map ctrl+shift+0 change_font_size all 0
            map cmd+0 change_font_size all 0

            # Colors
            cursor ${cu.hexstring palette.foreground}
            cursor_text_color background

            foreground ${cu.hexstring palette.foreground}
            background ${cu.hexstring palette.background}

            color0 ${cu.hexstring palette.color0}
            color1 ${cu.hexstring palette.color1}
            color2 ${cu.hexstring palette.color2}
            color3 ${cu.hexstring palette.color3}
            color4 ${cu.hexstring palette.color4}
            color5 ${cu.hexstring palette.color5}
            color6 ${cu.hexstring palette.color6}
            color7 ${cu.hexstring palette.color7}
            color8 ${cu.hexstring palette.color8}
            color9 ${cu.hexstring palette.color9}
            color10 ${cu.hexstring palette.color10}
            color11 ${cu.hexstring palette.color11}
            color12 ${cu.hexstring palette.color12}
            color13 ${cu.hexstring palette.color13}
            color14 ${cu.hexstring palette.color14}
            color15 ${cu.hexstring palette.color15}
          '';
        };
      };
  };
}
