{ ... }:
{
  kiln.fonts.homeManager =
    { pkgs, ... }:
    let
      # Build the official slab preset, but safely separate its package
      # metadata from the internal build plan name string.
      iosevka-slab = (pkgs.iosevka.override { set = "slab"; }).overrideAttrs (oldAttrs: {
        pname = "iosevka-slab";
      });
    in
    {
      home.packages = with pkgs; [
        font-awesome
        ubuntu-classic
        cascadia-code
        iosevka
        iosevka-slab
        julia-mono
        monoid
        nerd-fonts.iosevka
        nerd-fonts.monoid
        nerd-fonts.noto
        nerd-fonts.fira-code
        rubik

        font-manager
      ];

      # Fontconfig font fallbacks
      fonts.fontconfig = {
        enable = true;
        defaultFonts = {
          sansSerif = [
            "Rubik"
            "NotoSans Nerd Font"
            "Font Awesome 7 Free"
            "Noto Color Emoji"
          ];
          monospace = [
            "Iosevka Slab"
            "Iosevka Nerd Font"
            "Font Awesome 7 Free"
            "Noto Color Emoji"
          ];
          serif = [
            "NotoSerif Nerd Font"
            "Font Awesome 7 Free"
            "Noto Color Emoji"
          ];
        };
        configFile.custom-font-patterns = {
          enable = true;
          priority = 90;
          source = ./fontconfig.xml;
        };
      };
    };
}
