# Nix expressions used by codex.yax.
{
  "configDir" = config: "${config.xdg.configHome}/codex";
  "configDir2" = config: "${config.home.homeDirectory}/.codex";
  "source" = name: "codex-agent-${name}.toml";
  "file" = configDir: name: "${configDir}/agents/${name}.toml";
}
