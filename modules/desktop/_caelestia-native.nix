# Nix expressions used by caelestia.yax.
{
  "shellPackages" = inputs: system: inputs.caelestia-shell.packages.${system};
  "tyrian" = inputs: system: inputs.self.packages.${system}.tyrian;
  "wallpaperHook" = lib: pkgs: tyrian: ''
        # Caelestia discards its hook's stderr. Keep wallpaper failures visible in the journal.
        if ! error="$("${tyrian}" event wallpaper "$WALLPAPER_PATH" "$THUMBNAIL_PATH" 2>&1)"; then
          printf '%s\n' "$error" | ${lib.getExe' pkgs.systemd "systemd-cat"} -t tyrian-wallpaper -p err
          exit 1
        fi
      '';
  "nativeCli" = inputs: system: inputs.caelestia-shell.inputs.caelestia-cli.packages.${system}.default.override;
  "pythonImportsCheck" = old: old.pythonImportsCheck or [ ];
  "postInstallCheck" = old: old.postInstallCheck or "";
  "postInstallCheck2" = pkgs: tyrian: ''
          ${pkgs.python3.interpreter} ${./caelestia/test_bridge.py} "$out/bin" ${tyrian}
        '';
  "patchPhase" = tyrian: ''
          substitute ${./caelestia/tyrian_bridge.py} src/caelestia/tyrian_bridge.py \
            --replace-fail '@tyrian@' '${tyrian}'
          substituteInPlace pyproject.toml \
            --replace-fail 'caelestia = "caelestia:main"' \
            'caelestia = "caelestia.tyrian_bridge:main"
          caelestia-tyrian-render = "caelestia.tyrian_bridge:render"'
        '';
  "source" = cli: "${cli}/bin/caelestia-tyrian-render";
  "ExecStartPre" = tyrian: "-${tyrian} sync";
  "scale" = 0.5;
}
