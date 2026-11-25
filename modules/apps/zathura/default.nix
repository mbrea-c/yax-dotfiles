{ __findFile, ... }:
{
  kiln.zathura = {
    includes = [ <kiln/tyrian> ];
    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        color = config.lib.tyrian.color;
        python = pkgs.python3.withPackages (ps: [ ps.dbus-python ]);
      in
      {
        programs.zathura = {
          enable = true;
          extraConfig = lib.mkIf config.programs.tyrian.enable "include tyrian";
        };

        programs.tyrian.config.targets.zathura = {
          path = "${config.xdg.configHome}/zathura/tyrian";
          text = lib.generators.toKeyValue { mkKeyValue = k: v: ''set ${k} "${v}"''; } {
            default-bg = color "background";
            default-fg = color "foreground";
            recolor-lightcolor = color "background";
            recolor-darkcolor = color "foreground";
          };
          onChange = [
            "${python}/bin/python3"
            "${./reload.py}"
          ];
        };
      };
  };
}
