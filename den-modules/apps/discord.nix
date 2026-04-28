{
  kiln.discord.homeManager =
    { pkgs, ... }:
    {
      xdg.desktopEntries = {
        discord = {
          name = "Discord";
          type = "Application";
          terminal = false;
          exec = ''${pkgs.chromium}/bin/chromium --app="https://discord.com"'';
        };
      };
    };
}
