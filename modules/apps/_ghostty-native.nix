# Nix expressions used by ghostty.yax.
{
  "path" = config: "${config.xdg.configHome}/ghostty/tyrian.conf";
  "onChange" = lib: pkgs: /* bash */ ''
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
            '';
  "text" = color: ''
            background = ${color "background"}
            foreground = ${color "foreground"}
          '';
  "text2" = color: i: "palette = ${i}=${color "ansi.${i}"}\n";
}
