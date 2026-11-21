{ inputs, ... }:
{
  kiln.caelestia.homeManager =
    { pkgs, ... }:
    let
      inherit (pkgs.stdenv.hostPlatform) system;
      caelestia = inputs.caelestia-shell;
      cli = caelestia.inputs.caelestia-cli.packages.${system}.default.overrideAttrs (old: {
        # The CLI's custom patchPhase skips the regular patches attribute.
        src = pkgs.applyPatches {
          inherit (old) src;
          patches = [ ./caelestia-ansi-hues.patch ];
        };
      });
    in
    {
      imports = [ caelestia.homeManagerModules.default ];
      home.packages = with pkgs; [
        adw-gtk3
      ];

      programs.caelestia = {
        enable = true;
        package = caelestia.packages.${system}.with-cli.override { caelestia-cli = cli; };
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
            smartScheme = true;
          };
          background = {
            visualiser = {
              enabled = true;
              blur = true;
            };
          };
        };
        cli = {
          enable = true; # Also add caelestia-cli to path
          package = cli;
          settings = {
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
