# Nix expressions used by amethyst.yax.
{
  "url" = version: "https://github.com/ChrisDKN/Amethyst-Mod-Manager/releases/download/v${version}/AmethystModManager-${version}-x86_64.AppImage";
  "contents" = appimage: /* bash */ ''
            install -m755 "${appimage}" ./amethyst.AppImage
            ./amethyst.AppImage --appimage-extract
            mv AppDir "$out"
            test -x "$out/AppRun"
            substituteInPlace "$out/share/amethyst-mod-manager/Nexus/nxm_handler.py" \
              --replace-fail \
                '        flatpak_app_id = os.environ.get("FLATPAK_ID")' \
                '        nix_launcher = os.environ.get("AMETHYST_NIX_LAUNCHER")
                    if nix_launcher:
                        return f"{cls._quote_if_needed(nix_launcher)} --nxm %u"

                    flatpak_app_id = os.environ.get("FLATPAK_ID")'

            substituteInPlace "$out/share/amethyst-mod-manager/gui_qt/app.py" \
              --replace-fail \
                '        force_fresh = bool(force_fresh or force_downgrade_prompt)' \
                '        force_fresh = bool(force_fresh or force_downgrade_prompt)
                    if os.environ.get("AMETHYST_NIX_LAUNCHER"):
                        return'
          '';
  "contents2" = pname: version: "${pname}-${version}-extracted";
  "extraInstallCommands" = pname: contents: ''
            wrapProgram "$out/bin/${pname}" \
              --set AMETHYST_NIX_LAUNCHER "$out/bin/${pname}"

            install -Dm444 "${contents}/mod-manager.desktop" \
              "$out/share/applications/amethyst-mod-manager.desktop"
            install -Dm444 "${contents}/usr/share/icons/hicolor/256x256/apps/mod-manager.png" \
              "$out/share/icons/hicolor/256x256/apps/mod-manager.png"
            substituteInPlace "$out/share/applications/amethyst-mod-manager.desktop" \
              --replace-fail 'Exec=mod-manager %u' 'Exec=amethyst-mod-manager %u'
          '';
  "changelog" = version: "https://github.com/ChrisDKN/Amethyst-Mod-Manager/releases/tag/v${version}";
}
