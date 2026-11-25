{ inputs, ... }:
let
  homeModule =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.tyrian;
      packages = inputs.self.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      options.programs.tyrian = {
        enable = lib.mkEnableOption "Tyrian palette management";

        config = lib.mkOption {
          type = lib.types.attrsOf (pkgs.formats.json { }).type;
          default = { };
          example = {
            defaultScheme = "catppuccin-frappe";
          };
          description = "Tyrian settings written to tyrian/config.json.";
        };
      };

      config = lib.mkMerge [
        { lib.tyrian.color = role: "@tyrian(${role})@"; }
        (lib.mkIf cfg.enable {
          home.packages = [
            packages.tyrian
            packages.tyrian-ui
          ];
          xdg.configFile."tyrian/config.json".text = builtins.toJSON cfg.config;
          home.activation.tyrianTargets = lib.mkIf ((cfg.config.targets or { }) != { }) (
            lib.hm.dag.entryAfter [ "linkGeneration" ] ''
              run env XDG_CONFIG_HOME=${lib.escapeShellArg config.xdg.configHome} \
                XDG_STATE_HOME=${lib.escapeShellArg config.xdg.stateHome} \
                ${lib.getExe packages.tyrian} sync --targets-only
            ''
          );
        })
      ];
    };
in
{
  flake.homeManagerModules.tyrian = homeModule;
  kiln.tyrian.homeManager.imports = [ homeModule ];
}
