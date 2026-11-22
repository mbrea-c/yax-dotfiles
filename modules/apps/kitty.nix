{
  inputs,
  __findFile,
  ...
}:
{
  kiln.kitty = {
    includes = [ <kiln/synthetic-fonts> ];
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        tyrian = inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.tyrian;
        colors = pkgs.writeShellScript "tyrian-kitty-colors" ''
          exec ${lib.getExe tyrian} kitty
        '';
        reload =
          if pkgs.stdenv.hostPlatform.isLinux then
            ''
              set -o pipefail
              { ${lib.getExe' pkgs.procps "pgrep"} -u "$UID" -x '(kitty|\.kitty-wrapped)' || [[ $? == 1 ]]; } |
                ${pkgs.python3.interpreter} ${./kitty-reload.py}
            ''
          else
            ''
              /usr/bin/pkill -USR1 -u "$UID" -x kitty || [[ $? == 1 ]]
            '';
      in
      {
        xdg.configFile."tyrian/after-publish.d/kitty".source =
          pkgs.writeShellScript "tyrian-reload-kitty" reload;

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

            geninclude ${colors}
          '';
        };
      };
  };
}
