# Nix expressions used by scripts.yax.
{
  "makeWrapperArgs" = lib: pkgs: "${lib.makeBinPath (
              with pkgs;
              [
                fuzzel
                wl-clipboard
                wtype
              ]
            )}";
}
