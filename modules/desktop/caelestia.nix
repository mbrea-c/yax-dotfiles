{ inputs, ... }:
{
  kiln.caelestia.homeManager =
    { pkgs, ... }:
    {
      imports = [ inputs.caelestia-shell.homeManagerModules.default ];
      home.packages = with pkgs; [
        adw-gtk3
      ];

      programs.caelestia = {
        enable = true;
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
            useFahrenheit = false;
            useFahrenheitPerformance = false;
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
