# Nix expressions used by module.yax.
{
  "agentMarkdown" = name: agent: ''
        ---
        name: ${builtins.toJSON name}
        description: ${builtins.toJSON agent.description}
        ---

        ${agent.instructions}
      '';
  "description" = ''
            Global instructions shared by enabled providers.
            Definitions concatenate with newlines; use mkBefore or mkAfter to order
            additions, and mkForce to replace them. Read files with builtins.readFile.
          '';
  "description2" = ''
            Named skill directories containing SKILL.md and any supporting files.
            Each directory is passed intact to the enabled providers.
          '';
  "description3" = ''
            Named agents shared by enabled providers. Models, tools, permissions,
            and launch profiles remain in each provider's native configuration.
          '';
}
