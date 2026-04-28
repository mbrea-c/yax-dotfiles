{
  kiln.qt.homeManager =
    { pkgs, ... }:
    {
      qt = {
        enable = true;
        platformTheme.name = "qtct";
        style.name = "kvantum";
      };

      xdg.configFile."Kvantum/kvantum.kvconfig".source =
        (pkgs.formats.ini { }).generate "kvantum.kvconfig"
          {
            General.theme = "catppuccin-macchiato-blue";
          };

      systemd.user.sessionVariables = {
        QT_QPA_PLATFORM = "wayland";
      };

      home.packages = with pkgs; [
        (catppuccin-kvantum.override {
          accent = "blue";
          variant = "macchiato";
        })
        libsForQt5.qtstyleplugin-kvantum
        libsForQt5.qt5ct
        papirus-folders
      ];
    };
}
