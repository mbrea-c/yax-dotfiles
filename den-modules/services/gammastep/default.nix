{ den, ... }:
{
  kiln.gammastep.homeManager =
    { pkgs, ... }:
    let
      make-srv =
        { desc, exec, ... }:
        den.lib.systemd.make-session-service {
          target = "hyprland-session.target";
          inherit desc exec;
        };
    in
    {
      home.packages = with pkgs; [
        gammastep
      ];

      systemd.user.services = {
        gammastep-srv = make-srv {
          desc = "Night light for wayland sessions";
          exec = "${pkgs.gammastep}/bin/gammastep";
        };
      };

      xdg.configFile = {
        "gammastep" = {
          source = ./config;
          recursive = true;
        };
      };
    };
}
