# aibox

Include `<kiln/aibox>` in your Den aspect, then configure its Home Manager options.
Only providers enabled through `programs.{codex,kiro-cli,claude-code,opencode}.enable`
write files; aibox does not enable or install them.

`module.nix` defines the shared options and provider mappings; `default.nix`
holds personal aibox configuration. Both are automatically imported Den modules.

```nix
kiln.aibox = {
  instructions = builtins.readFile ./ai/instructions.md;
  skills.nix = ./ai/skills/nix;
  agents.reviewer = {
    description = "Review changes for correctness and maintainability.";
    instructions = builtins.readFile ./ai/agents/reviewer.md;
  };
};
```

Instructions use `types.lines`. Definitions from multiple modules concatenate;
`mkBefore` and `mkAfter` control their order, and `mkForce` replaces them.
The same applies to an agent's instructions.

```nix
# In another Home Manager module:
kiln.aibox.instructions = lib.mkAfter ''
  Prefer small, readable changes.
'';
kiln.aibox.agents.reviewer.instructions = lib.mkAfter ''
  Check that error paths preserve useful context.
'';
```

Each provider receives defaults for its context and individual skills/agents.
Native options can replace these defaults or add provider-specific settings.
To append to a provider's default context, keep the same override priority:

```nix
programs.codex.context = lib.mkDefault (lib.mkAfter ''
  Codex-specific instructions go here.
'');
# A plain assignment replaces the shared default instead.
```

`mkAfter` controls ordering, not override priority. The shared instructions
should normally use plain assignments, so downstream additions also merge at
normal priority.

| Provider | Global instructions | Skills | Agents |
| --- | --- | --- | --- |
| Codex | `programs.codex.context` | `programs.codex.skills` | `programs.codex.agents` |
| Kiro CLI | `programs.kiro-cli.context` | `programs.kiro-cli.skills` | `programs.kiro-cli.agents` |
| Claude Code | `programs.claude-code.context` | `programs.claude-code.skills` | `programs.claude-code.agents` |
| OpenCode | `programs.opencode.context` | `programs.opencode.skills` | `programs.opencode.agents` |

Codex agents use TOML fields; Kiro agents use JSON fields. These options extend
the pinned Home Manager modules, which do not yet expose agent files for Codex
or configuration for Kiro. Each generated field is a default, allowing native
options such as `programs.codex.agents.reviewer.model` or
`programs.kiro-cli.agents.reviewer.tools` to be added independently.

Claude Code and OpenCode agents are Markdown with frontmatter; each rendered
agent is a default. Use shared agent fields to extend the prompt, or replace a
native agent entry to customize its frontmatter. Native launch profiles, model
choices, tools, permissions, and primary/subagent modes remain provider-specific.

Skills are complete directories, preserving scripts, references, and assets.
Providers use their native skill locations. Kiro custom agents receive explicit
resources for global/project steering and skills, which they do not load by
default. No existing personal AI files are imported or migrated.

References: [Codex](https://learn.chatgpt.com/docs/agent-configuration/subagents),
[Kiro](https://kiro.dev/docs/custom-agents/configuration-reference/),
[Claude Code](https://code.claude.com/docs/en/sub-agents),
[OpenCode](https://opencode.ai/v2/docs/agents/),
[Agent Skills](https://agentskills.io/specification).
