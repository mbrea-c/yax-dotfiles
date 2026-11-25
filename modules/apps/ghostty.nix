{ __findFile, ... }:
{
  kiln.ghostty = {
    includes = [
      <kiln/tyrian>
      <kiln/synthetic-fonts>
    ];
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        color = config.lib.tyrian.color;
        path = "${config.xdg.configHome}/ghostty/tyrian.conf";
      in
      {
        programs.tyrian.config.targets.ghostty = {
          inherit path;
          onChange = lib.mkIf pkgs.stdenv.hostPlatform.isLinux [
            (pkgs.writeShellScript "tyrian-reload-ghostty" ''
              if [[ -z "''${DBUS_SESSION_BUS_ADDRESS:-}" && ! -S "''${XDG_RUNTIME_DIR:-}/bus" ]]; then
                exit 0
              fi
              busctl=${lib.getExe' pkgs.systemd "busctl"}
              app=com.mitchellh.ghostty
              owner=$("$busctl" --user call org.freedesktop.DBus /org/freedesktop/DBus \
                org.freedesktop.DBus NameHasOwner s "$app") || exit 1
              if [[ $owner == 'b true' ]]; then
                "$busctl" --user --auto-start=no call "$app" /com/mitchellh/ghostty \
                  org.gtk.Actions Activate 'sava{sv}' reload-config 0 0
              fi
            '')
          ];
          text = ''
            background = ${color "background"}
            foreground = ${color "foreground"}
          ''
          + lib.concatMapStrings (i: "palette = ${i}=${color "ansi.${i}"}\n") (map toString (lib.range 0 15));
        };

        programs.ghostty = {
          enable = true;
          settings = {
            # Not `monospace`: ghostty does not resolve fontconfig aliases, so it
            # never finds a family by that name and silently falls back to its
            # own default instead of anything in fontconfig.xml.
            font-family = config.kiln.syntheticFonts.terminal.familyName;
            font-size = 11;
            config-file = lib.mkIf config.programs.tyrian.enable path;
          };
        };
      };
  };
}
