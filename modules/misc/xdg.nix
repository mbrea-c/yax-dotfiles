{
  kiln.xdg.homeManager =
    { pkgs, ... }:
    {
      xdg.portal.config.common.default = "*";
      xdg = {
        enable = true;
        userDirs = {
          createDirectories = true;
          desktop = "/home/manuel/Desktop";
          documents = "/home/manuel/Documents";
          download = "/home/manuel/Downloads";
          music = "/home/manuel/Music";
          pictures = "/home/manuel/Pictures";
          videos = "/home/manuel/Videos";
        };
        mimeApps = {
          enable = true;
          defaultApplications = {
            # Check mime-types using `xdg-mime query filetype filename.extension`
            "image/png" = "swayimg.desktop";
            "image/jpeg" = "swayimg.desktop";
            "image/jpg" = "swayimg.desktop";
            "image/webp" = "swayimg.desktop";
            "image/gif" = "swayimg.desktop";
            "image/avif" = "swayimg.desktop";
            "image/tiff" = "swayimg.desktop";
            "text/html" = "firefox-beta.desktop";
            "application/pdf" = "org.pwmt.zathura.desktop";
            "x-scheme-handler/http" = "firefox-beta.desktop";
            "x-scheme-handler/https" = "firefox-beta.desktop";
          };
          associations.added = {
            "image/png" = [ "swayimg.desktop" ];
            "image/jpeg" = [ "swayimg.desktop" ];
            "image/jpg" = [ "swayimg.desktop" ];
            "image/webp" = [ "swayimg.desktop" ];
            "image/gif" = [ "swayimg.desktop" ];
            "image/avif" = [ "swayimg.desktop" ];
            "image/tiff" = [ "swayimg.desktop" ];
          };
        };
      };
    };
}
