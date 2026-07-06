# 0008. Reactive UI rendering library

- Status: accepted
- Last updated: 2026-06-24
- Commits: TBD
- Related: -

## Context

The chat UI under `lua/agentic/ui` writes buffers imperatively: ACP traffic
drives direct `nvim_buf_set_lines` / extmark calls through `MessageWriter` and
friends. State and rendering are interleaved, which is the root of the
subsystem's recurring failures — stale trailing lines on content shrink, lost
folds, auto-scroll races, permission reanchor bugs (see ADRs 0001–0003).

The experiment: rebuild the panel as a pure `state → render` projection, where
ACP callbacks mutate a store and the view is a side-effect-free function of that
store. The open question was which rendering library to build the view on.
Three were prototyped against an identical store/bridge/controller spine so the
view layer was the only variable:

- `nui-components` — reactive signals; declarative component tree.
- `volt` — manual redraw; one display buffer drawn with `virt_text` extmarks.
- `morph.nvim` — React-like `h()` tree, diffed and patched per region.

All three shared `agentic.reactive.acp_bridge` (store-agnostic, driven through a
common mutation API) and near-identical controllers, so the comparison measured
only the cost and ergonomics of each rendering model.

Findings per library:

- **volt** renders `virt_text` extmarks onto existing buffer rows. Extmarks
  cannot attach to non-existent rows, so an unbounded transcript requires
  manually growing a blank backing buffer to fit before every redraw — a
  hand-rolled equivalent of auto-scroll. Sections are coarse: transcript and
  sidebar share one grid section, so any change redraws the whole body. volt is
  display-only, so the prompt must be a second real buffer/window.
- **morph** patches only changed regions (real buffer text, not `virt_text`), so
  it scrolls and grows like any buffer and is flicker-free by construction. But
  it has no column primitive: a true side-by-side transcript+sidebar would
  require zipping rendered lines, discarding per-segment highlights and per-tag
  keymaps. The prototype fell back to a vertical layout. Like volt, it keeps its
  buffer modifiable to detect edits, so the prompt must be a separate buffer.
- **nui-components** is float-only (every component is a `NuiPopup`), so a real
  split is not possible; the panel is a float docked over a real vsplit, sized
  to the split window. It is the only library of the three with a true column
  layout and a cleanly-isolated embedded text input. Streaming emits one chunk
  per token, which repaints the whole transcript buffer per token (flicker);
  this is coalesced with a 40 ms transcript debounce.

## Current decision

The reactive panel is built on `nui-components`. The implementation lives in
`lua/agentic/reactive`:

- `session_store` — per-field `nui-components` signals; the single source of
  truth. The view is a pure projection; mutations reassign references (signals
  react to reference changes, not in-place mutation).
- `view` — declarative component tree: a `columns` layout of a main column
  (transcript + status + `text_input` prompt) and a metadata sidebar (session
  info, thoughts toggle, tasks, permissions). Transcript binding coalesces
  rapid updates via `transcript_lines`' `debounce`.
- `acp_bridge` — routes ACP callbacks into store mutations.
- `controller` — owns the live `ACPClient` + session id; wires store→view→agent.

The panel docks via a real `botright vsplit` with the float rendered
`relative = "win"` over it (`View:render` / `View:_sync_size`), so the editor
reflows like a true split while the reactive machinery stays intact.

`volt` and `morph` prototypes were removed, along with their `.dev` deps.
`nui.nvim` + `nui-components.nvim` remain in `.dev` (rtp-prepended at load).

## Consequences

- The view carries no UI state; all rendered state lives in the store, so the
  recurring imperative-write bugs (stale lines, fold loss, scroll races) are
  structurally precluded rather than patched.
- Adds a runtime dependency on `nui-components` (and `nui.nvim`).
- The panel is a docked float, not a native split. Float geometry must track the
  backing split window on resize (`VimResized` + `WinResized`) and tear down on
  `WinClosed` for any owned window — float-only rendering's standing cost.
- Per-token streaming requires an explicit transcript debounce; without it the
  whole transcript buffer repaints per token (flicker).
- Signal correctness depends on reassigning references on every mutation. An
  in-place table mutation silently fails to notify observers
  (`session_store.test.lua` guards this).

## Rejected / superseded alternatives

| Option | Reason rejected |
| ------ | --------------- |
| `volt` | Display-only `virt_text` model needs manual backing-buffer growth for an unbounded transcript; coarse section granularity redraws the whole body on any change; no embedded input. |
| `morph.nvim` | No column primitive — a side-by-side panel would discard per-segment highlights and per-tag keymaps; forced vertical layout; no embedded input. |
| Keep imperative `lua/agentic/ui` writes | The interleaving of state and rendering is the source of the stale-line / fold-loss / scroll-race bug class this rewrite removes. |

## Changelog

| Date       | Commit | Change                                                       |
| ---------- | ------ | ------------------------------------------------------------ |
| 2026-06-24 | TBD    | Initial decision: build the reactive panel on nui-components. |

## Sources

- [grapp-dev/nui-components.nvim](https://github.com/grapp-dev/nui-components.nvim)
- [MunifTanjim/nui.nvim](https://github.com/MunifTanjim/nui.nvim)
