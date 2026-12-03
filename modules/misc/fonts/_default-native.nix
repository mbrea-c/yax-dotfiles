# Nix expressions used by default.yax.
{
  "packages" = pkgs: with pkgs; [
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
}
