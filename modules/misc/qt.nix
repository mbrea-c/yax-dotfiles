{
  kiln.qt.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      caelestia = config.programs.caelestia.enable or false;
      settings = name: {
        Appearance = {
          style = "Fusion";
          custom_palette = true;
          color_scheme_path = "${config.xdg.configHome}/${name}/tyrian.conf";
        };
      };
    in
    {
      qt = {
        enable = true;
        platformTheme.name = "qtct";
        style.name = if caelestia then "Fusion" else "kvantum";
        qt5ctSettings = lib.mkIf caelestia (settings "qt5ct");
        qt6ctSettings = lib.mkIf caelestia (settings "qt6ct");
      };

      xdg.configFile."Kvantum/kvantum.kvconfig" = lib.mkIf (!caelestia) {
        source = (pkgs.formats.ini { }).generate "kvantum.kvconfig" {
          General.theme = "catppuccin-macchiato-blue";
        };
      };

      systemd.user.sessionVariables.QT_QPA_PLATFORM = "wayland";

      home.packages = [
        pkgs.papirus-folders
      ]
      ++ lib.optionals (!caelestia) (
        with pkgs;
        [
          (catppuccin-kvantum.override {
            accent = "blue";
            variant = "macchiato";
          })
          libsForQt5.qtstyleplugin-kvantum
          libsForQt5.qt5ct
        ]
      );
    };
}
