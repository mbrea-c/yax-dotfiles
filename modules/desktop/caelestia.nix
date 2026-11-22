{ inputs, ... }:
{
  kiln.caelestia.homeManager =
    { lib, pkgs, ... }:
    let
      system = pkgs.stdenv.hostPlatform.system;
      shellPackages = inputs.caelestia-shell.packages.${system};
      tyrian = lib.getExe inputs.self.packages.${system}.tyrian;
      wallpaperHook = pkgs.writeShellScript "tyrian-wallpaper-changed" ''
        # Caelestia discards its hook's stderr. Keep wallpaper failures visible in the journal.
        if ! error="$("${tyrian}" event wallpaper "$WALLPAPER_PATH" "$THUMBNAIL_PATH" 2>&1)"; then
          printf '%s\n' "$error" | ${lib.getExe' pkgs.systemd "systemd-cat"} -t tyrian-wallpaper -p err
          exit 1
        fi
      '';
      nativeCli = inputs.caelestia-shell.inputs.caelestia-cli.packages.${system}.default.override {
        qtctStyle = "Fusion";
      };
      cli = nativeCli.overrideAttrs (old: {
        pythonImportsCheck = (old.pythonImportsCheck or [ ]) ++ [ "caelestia.tyrian_bridge" ];
        doInstallCheck = pkgs.stdenv.buildPlatform.canExecute pkgs.stdenv.hostPlatform;
        postInstallCheck = (old.postInstallCheck or "") + ''
          ${pkgs.python3.interpreter} ${./caelestia/test_bridge.py} "$out/bin" ${tyrian}
        '';
        patchPhase = old.patchPhase + ''
          substitute ${./caelestia/tyrian_bridge.py} src/caelestia/tyrian_bridge.py \
            --replace-fail '@tyrian@' '${tyrian}'
          substituteInPlace pyproject.toml \
            --replace-fail 'caelestia = "caelestia:main"' \
            'caelestia = "caelestia.tyrian_bridge:main"
          caelestia-tyrian-render = "caelestia.tyrian_bridge:render"'
        '';
      });
    in
    {
      imports = [ inputs.caelestia-shell.homeManagerModules.default ];
      home.packages = with pkgs; [
        adw-gtk3
      ];

      xdg.configFile."tyrian/after-publish.d/caelestia".source = "${cli}/bin/caelestia-tyrian-render";
      systemd.user.services.caelestia.Service.ExecStartPre = [ "-${tyrian} sync" ];

      programs.caelestia = {
        enable = true;
        package = shellPackages.with-cli.override { caelestia-cli = cli; };
        systemd = {
          enable = true; # if you prefer starting from your compositor
          target = "hyprland-session.target";
          environment = [ ];
        };
        settings = {
          paths.wallpaperDir = "~/Pictures/wallpapers";
          launcher = {
            vimKeybinds = true;
          };
          session = {
            vimKeybinds = true;
          };
          appearance = {
            rounding.scale = 0.5;
            font = {
              mono.family = "monospace";
            };
          };
          dashboard = {
            showOnHover = false;
          };
          border = {
            rounding = 10;
          };
          services = {
            weatherUnits = "Celsius";
            sensorUnits = "Celsius";
            smartScheme = false;
          };
          background = {
            visualiser = {
              enabled = true;
              blur = true;
            };
          };
        };
        cli = {
          enable = true;
          package = cli;
          settings = {
            wallpaper.postHook = toString wallpaperHook;
            theme = {
              enableTerm = false;
              enableGtk = true;
              enableQt = true;
            };
          };
        };
      };
    };
}
