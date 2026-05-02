{ den, ... }:
{
  kiln.quickshell-one.homeManager =
    { pkgs, ... }:
    {
      xdg.configFile = {
        "quickshell" = {
          source = ./quickshell;
          recursive = true;
        };
      };

      systemd.user.services = {
        quickshell = den.lib.systemd.make-session-service {
          target = "sway-session.target";
          desc = "Quickshell";
          exec = "${pkgs.quickshell}/bin/quickshell";
        };
      };

      home.packages = [ pkgs.quickshell ];
    };
}
