# Nix expressions used by qt.yax.
{
  "caelestia" = config: config.programs.caelestia.enable or false;
  "color_scheme_path" = config: name: "${config.xdg.configHome}/${name}/tyrian.conf";
  "Kvantum-kvantum-kvconfig" = caelestia: !caelestia;
  "packages" = pkgs: with pkgs;
        [
          (catppuccin-kvantum.override {
            accent = "blue";
            variant = "macchiato";
          })
          libsForQt5.qtstyleplugin-kvantum
          libsForQt5.qt5ct
        ];
  "packages2" = caelestia: !caelestia;
}
