# Nix expressions used by default.yax.
{
  "exec" = pkgs: "${pkgs.networkmanagerapplet}/bin/nm-applet";
  "exec2" = pkgs: "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
}
