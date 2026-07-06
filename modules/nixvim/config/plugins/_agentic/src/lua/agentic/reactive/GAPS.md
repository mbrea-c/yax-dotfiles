# Reactive UI — gap analysis vs. the legacy UI

What the legacy UI (`lua/agentic/ui/` + `session_manager.lua` + `init.lua`)
handles that the reactive experiment (`lua/agentic/reactive/`) does not yet.
Tiered by how much it blocks real use. Kept co-located with the experiment;
delete or fold into an ADR once the experiment graduates or is dropped.

## What reactive already has (parity or better)

- Transcript streaming with token coalescing.
- Tool-call rendering — `[kind]` tag, per-status colours, expand/collapse
  (`za`/`zR`/`zM`), raw input/output display. Richer than legacy.
- Thoughts toggle, plan/tasks sidebar.
- Permission display **and** response (`;;1`..`;;9`).
- Queue / steer / cancel for prompt interjection. Legacy has none of these.
- Session restore — picker + Kiro filesystem fallback + load_session replay.
- Model / mode pickers (`;;m` / `;;M`).
- Status spinner, prompt-clear-on-submit, transcript wrap, rotating hints,
  sidebar width clamp, focus safety net.

## Tier 1 — blocks real work

- **Context input is entirely missing.** The panel is send-text / read-reply
  only. No file attach, no `@`-mention picker, no code-selection capture, no
  diagnostics-to-context. Legacy: `FileList`, `CodeSelection`, `DiagnosticsList`
  + `file_picker`, and the `add_file` / `add_selection_or_file_to_context` /
  `add_*_diagnostics` public API.
- **No system-info injection.** Legacy injects OS/shell/git/project on the first
  prompt (`SessionManager:_get_system_info`). Reactive sends the bare text.
- **No slash commands.** No `/` completion, no `available_commands_update`
  capture, no `/new`. Legacy: `SlashCommands` + auto-trigger.
- **No real diff view.** Reactive shows raw `diff.old`/`diff.new` lines inside
  the expanded tool body; legacy has syntax-highlighted inline diff, side-by-side
  split (`diff_split_view`), and hunk navigation (`hunk_navigation`).
- **Multi-tab safety.** AGENTS.md mandates every feature be multi-tab safe.
  Legacy uses a per-tab `SessionRegistry`. Reactive holds a single module-level
  `active` controller in `init.lua` — a second tab collides. This is
  architectural debt that every reactive feature inherits. (Being addressed:
  shared-session-with-multiple-views model.)

## Tier 2 — important polish / correctness

- **Hooks.** Legacy fires 6 lifecycle hooks (`on_prompt_submit`,
  `on_file_edit`, `on_response_complete`, `on_session_update`,
  `on_request_permission`, `on_create_session_response`). Reactive fires none.
- **Buffer reload after agent edits.** Legacy `checktime` / `FileChangedShell`
  auto-reloads open buffers the agent edited. Reactive does nothing.
- **Chat navigation.** Legacy `]]`/`[[` (headings), `]t`/`[t` (tool calls).
  Reactive has none.
- **Provider switch with history replay.** Legacy `switch_provider`. Reactive
  picks a provider only at open.
- **Thought-level / effort config.** Legacy has a 3rd config picker beyond
  model+mode. Reactive does model + mode only.
- **History fidelity on restore.** Legacy preserves per-message provider name +
  timestamp on replay. Reactive restore renders text but drops that metadata.
- **Config-driven keymaps.** Legacy keymaps live under `Config.keymaps.*`.
  Reactive's `;;`-prefixed binds are hardcoded in `view.lua`.
- **Layout options.** Legacy supports left/right/bottom + rotation. Reactive is
  right-vsplit only.

## Tier 3 — niceties

- Image paste from clipboard.
- Todo/plan auto-close when all complete.
- Extra spinner states (e.g. "searching").
- Welcome header / session banner.
- Floating help / error modals.
- Winbar / window decoration, tab-aware buffer naming.
- Permission focus cycling across multiple simultaneous pending requests.
