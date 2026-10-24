{
  kiln.aibox.homeManager =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.kiln.aibox;

      # Render the shared agent fields as Markdown with YAML-compatible JSON frontmatter.
      agentMarkdown = name: agent: ''
        ---
        name: ${builtins.toJSON name}
        description: ${builtins.toJSON agent.description}
        ---

        ${agent.instructions}
      '';
    in
    {
      options.kiln.aibox = {
        instructions = lib.mkOption {
          type = lib.types.lines;
          default = "";
          description = ''
            Global instructions shared by enabled providers.
            Definitions concatenate with newlines; use mkBefore or mkAfter to order
            additions, and mkForce to replace them. Read files with builtins.readFile.
          '';
        };

        skills = lib.mkOption {
          type = lib.types.attrsOf lib.types.path;
          default = { };
          description = ''
            Named skill directories containing SKILL.md and any supporting files.
            Each directory is passed intact to the enabled providers.
          '';
        };

        agents = lib.mkOption {
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                description = lib.mkOption {
                  type = lib.types.str;
                  description = "When to use this agent.";
                };

                instructions = lib.mkOption {
                  type = lib.types.lines;
                  description = "Agent instructions; definitions concatenate like the global instructions.";
                };
              };
            }
          );
          default = { };
          description = ''
            Named agents shared by enabled providers. Models, tools, permissions,
            and launch profiles remain in each provider's native configuration.
          '';
        };
      };

      config.programs = {
        codex = {
          context = lib.mkDefault cfg.instructions;
          skills = lib.mapAttrs (_: lib.mkDefault) cfg.skills;
          agents = lib.mapAttrs (name: agent: {
            name = lib.mkDefault name;
            description = lib.mkDefault agent.description;
            developer_instructions = lib.mkDefault agent.instructions;
          }) cfg.agents;
        };

        kiro-cli = {
          context = lib.mkDefault cfg.instructions;
          skills = lib.mapAttrs (_: lib.mkDefault) cfg.skills;
          agents = lib.mapAttrs (name: agent: {
            name = lib.mkDefault name;
            description = lib.mkDefault agent.description;
            prompt = lib.mkDefault agent.instructions;
            # Custom Kiro agents must explicitly opt into steering and skill discovery.
            resources = lib.mkDefault [
              "file://~/.kiro/steering/**/*.md"
              "file://.kiro/steering/**/*.md"
              "skill://~/.kiro/skills/*/SKILL.md"
              "skill://.kiro/skills/*/SKILL.md"
            ];
          }) cfg.agents;
        };

        claude-code = {
          context = lib.mkDefault cfg.instructions;
          skills = lib.mapAttrs (_: lib.mkDefault) cfg.skills;
          agents = lib.mapAttrs (name: agent: lib.mkDefault (agentMarkdown name agent)) cfg.agents;
        };

        opencode = {
          context = lib.mkDefault cfg.instructions;
          skills = lib.mapAttrs (_: lib.mkDefault) cfg.skills;
          agents = lib.mapAttrs (name: agent: lib.mkDefault (agentMarkdown name agent)) cfg.agents;
        };
      };
    };
}
