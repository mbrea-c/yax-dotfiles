{ ... }:
{
  kiln.fonts.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        font-awesome
        ubuntu-classic
        cascadia-code
        iosevka
        (
          (
            iosevka.overrideAttrs (oldAttrs: {
              pname = "iosevka-slab";
            })
            // {
              override = args: iosevka.override (args // { set = "slab"; });
            }
          ).override
          { }
        )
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
