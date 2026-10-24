{
  kiln.aibox.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.programs.codex;
      toml = pkgs.formats.toml { };
      configDir =
        if config.home.preferXdgDirectories then
          "${config.xdg.configHome}/codex"
        else
          "${config.home.homeDirectory}/.codex";
    in
    {
      # Home Manager has no native option for standalone Codex agent files yet.
      options.programs.codex.agents = lib.mkOption {
        type = lib.types.attrsOf toml.type;
        default = { };
        description = "Native Codex agent definitions written to CODEX_HOME/agents/<name>.toml.";
      };

      config = lib.mkIf cfg.enable {
        home.file = lib.mapAttrs' (
          name: agent:
          lib.nameValuePair "${configDir}/agents/${name}.toml" {
            source = toml.generate "codex-agent-${name}.toml" agent;
          }
        ) cfg.agents;
      };
    };
}
