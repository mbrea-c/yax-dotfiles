{ ... }:
{
  kiln.eumetsat-wallpaper.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      updateWallpaper = pkgs.writeShellApplication {
        name = "eumetsat-wallpaper-update";
        runtimeInputs = [
          config.programs.caelestia.cli.package
          pkgs.coreutils
          pkgs.curl
          pkgs.findutils
          pkgs.hyprland
          pkgs.jq
        ];
        text = builtins.readFile ./update.sh;
      };
      wallpaperVideo = pkgs.writeShellApplication {
        name = "eumetsat-wallpaper-video";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.ffmpeg
          pkgs.findutils
          pkgs.util-linux
        ];
        text = builtins.replaceStrings
          [ "@font@" ]
          [ "${pkgs.dejavu_fonts}/share/fonts/truetype/DejaVuSans.ttf" ]
          (builtins.readFile ./video.sh);
      };
    in
    {
      home.packages = [
        updateWallpaper
        wallpaperVideo
      ];

      systemd.user.services.eumetsat-wallpaper-update = {
        Unit = {
          Description = "Update the EUMETSAT wallpaper";
          After = [
            "caelestia.service"
            "hyprland-session.target"
          ];
          PartOf = [ "hyprland-session.target" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = lib.getExe updateWallpaper;
          UMask = "0077";
        };
      };

      systemd.user.timers.eumetsat-wallpaper-update = {
        Unit = {
          Description = "Check for a new EUMETSAT wallpaper every minute";
          After = [ "hyprland-session.target" ];
          PartOf = [ "hyprland-session.target" ];
        };
        Timer = {
          OnActiveSec = "5s";
          OnUnitActiveSec = "60s";
          AccuracySec = "1s";
        };
        Install.WantedBy = [ "hyprland-session.target" ];
      };
    };
}
