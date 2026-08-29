{ ... }:
{
  kiln.fonts.homeManager =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        font-awesome
        ubuntu-classic
        cascadia-code
        iosevka-bin
        (pkgs.iosevka-bin.override { variant = "Slab"; })
        julia-mono
        monoid
        nerd-fonts.iosevka
        nerd-fonts.monoid
        nerd-fonts.noto
        nerd-fonts.fira-code
        rubik

        # Commented out due to build failure
        # font-manager
      ];

      # Fontconfig font fallbacks
      fonts.fontconfig = {
        enable = true;
        configFile.custom-font-patterns = {
          enable = true;
          priority = 90;
          source = ./fontconfig.xml;
        };
      };
    };
}
