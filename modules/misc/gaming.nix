{ __findFile, ... }:
{
  kiln.gaming = {
    includes = [ <kiln/amethyst> ];

    nixos = { pkgs, ... }: {
      hardware.graphics = {
        enable = true;
        enable32Bit = true;

        extraPackages = [
          pkgs.amdvlk
        ];
      };

      programs.gamescope = {
        enable = true;
        capSysNice = true;
      };
      programs.gamemode = {
        enable = true;
        enableRenice = true;
      };
    };

    homeManager =
      { pkgs, ... }:
      {
        home.packages = [
          (pkgs.heroic.override {
            extraPkgs = pkgs: [
              pkgs.gamescope
              pkgs.mangohud
            ];
          })
        ];
      };
  };
}
