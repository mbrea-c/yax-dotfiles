# Nix expressions used by kiro.yax.
{
  "file" = name: ".kiro/skills/${name}";
  "source" = name: "kiro-agent-${name}.json";
  "file2" = name: ".kiro/agents/${name}.json";
}
