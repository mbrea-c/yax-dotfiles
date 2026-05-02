{
  kiln.flatpak = {
    nixos = {
      appstream.enable = true;
      services.flatpak.enable = true;
    };

    homeManager = {
      home.sessionVariables = {
        # Flatpak XDG_DATA_DIRS
        XDG_DATA_DIRS = "$XDG_DATA_DIRS:/usr/share:/var/lib/flatpak/exports/share:$HOME/.local/share/flatpak/exports/share";
      };
    };
  };
}
