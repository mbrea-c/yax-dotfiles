{
  kiln.aibox.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.kiro-cli;
      json = pkgs.formats.json { };
    in
    {
      # Extend Home Manager's installation-only Kiro module with native configuration.
      options.programs.kiro-cli = {
        context = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = "Global Kiro steering written to ~/.kiro/steering/AGENTS.md.";
        };

        skills = lib.mkOption {
          type = lib.types.attrsOf lib.types.path;
          default = { };
          description = "Named skill directories linked into ~/.kiro/skills/.";
        };

        agents = lib.mkOption {
          type = lib.types.attrsOf json.type;
          default = { };
          description = "Native Kiro agent definitions written to ~/.kiro/agents/<name>.json.";
        };
      };

      config = lib.mkIf cfg.enable {
        home.file = lib.mkMerge [
          {
            ".kiro/steering/AGENTS.md" = lib.mkIf (cfg.context != "") {
              text = cfg.context;
            };
          }
          (lib.mapAttrs' (
            name: source:
            lib.nameValuePair ".kiro/skills/${name}" {
              inherit source;
            }
          ) cfg.skills)
          (lib.mapAttrs' (
            name: agent:
            lib.nameValuePair ".kiro/agents/${name}.json" {
              source = json.generate "kiro-agent-${name}.json" agent;
            }
          ) cfg.agents)
        ];
      };
    };
}
