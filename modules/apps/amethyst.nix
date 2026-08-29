{
  kiln.amethyst.homeManager =
    { pkgs, ... }:
    let
      amethystModManager =
        let
          pname = "amethyst-mod-manager";
          version = "2.3.0";
          appimage = pkgs.fetchurl {
            url = "https://github.com/ChrisDKN/Amethyst-Mod-Manager/releases/download/v${version}/AmethystModManager-${version}-x86_64.AppImage";
            hash = "sha256-8ztyvLXEonHY0RTTt+shOVCkvVg7J1u1qm1eB1VL+1Y=";
          };
          # quick-sharun uses an embedded DwarFS image, which
          # appimageTools.extract does not currently support. Its static
          # uruntime can extract that image without FUSE.
          contents = pkgs.runCommand "${pname}-${version}-extracted" { } ''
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
        in
        pkgs.appimageTools.wrapAppImage {
          inherit pname version;
          src = contents;

          nativeBuildInputs = [ pkgs.makeWrapper ];

          extraInstallCommands = ''
            wrapProgram "$out/bin/${pname}" \
              --set AMETHYST_NIX_LAUNCHER "$out/bin/${pname}"

            install -Dm444 "${contents}/mod-manager.desktop" \
              "$out/share/applications/amethyst-mod-manager.desktop"
            install -Dm444 "${contents}/usr/share/icons/hicolor/256x256/apps/mod-manager.png" \
              "$out/share/icons/hicolor/256x256/apps/mod-manager.png"
            substituteInPlace "$out/share/applications/amethyst-mod-manager.desktop" \
              --replace-fail 'Exec=mod-manager %u' 'Exec=amethyst-mod-manager %u'
          '';

          meta = {
            description = "Linux-native mod manager for a variety of games";
            homepage = "https://github.com/ChrisDKN/Amethyst-Mod-Manager";
            changelog = "https://github.com/ChrisDKN/Amethyst-Mod-Manager/releases/tag/v${version}";
            license = pkgs.lib.licenses.gpl3Plus;
            mainProgram = "amethyst-mod-manager";
            platforms = [ "x86_64-linux" ];
          };
        };
    in
    {
      home.packages = [ amethystModManager ];
    };
}
