{
  inputs,
  __findFile,
  ...
}:
{
  kiln.kitty = {
    includes = [
      <kiln/colors>
      <kiln/synthetic-fonts>
    ];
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
            # Not `monospace`: kitty resolves a family through fontconfig but then
            # picks the bold/italic faces itself, from within that one family, so
            # the fontconfig rules for those never apply. Pointing it at a family
            # that already contains the faces we want makes that moot, and lets
            # bold/italic stay on `auto`.
            font_family family=${config.kiln.syntheticFonts.terminal.familyName}
            confirm_os_window_close 2
            remember_window_size no
            placement_strategy top-left

            # Permit OSC 52 clipboard reads without a confirmation prompt. The
            # default asks on read; remote nvim (OSC 52 provider over SSH) then
            # prompts on every paste/register read. Only trusted hosts are
            # connected to, so silent reads are acceptable.
            clipboard_control write-clipboard write-primary read-clipboard read-primary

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
