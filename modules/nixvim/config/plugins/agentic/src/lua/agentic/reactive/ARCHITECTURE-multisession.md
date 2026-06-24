# Reactive multi-session / multi-view architecture (proposed)

Status: PROPOSAL — review before implementing. Replaces the single
module-level `active` controller in `init.lua`.

## Goal

- Default: ONE shared session; every tab that opens the panel is a VIEW onto it.
- Multiple sessions only on explicit request (`:AgenticReactiveNewSession`).
- A tab's view can point at any live session.
- Multi-tab safe (AGENTS.md): no module-level mutable per-tab state except the
  registry itself, which is keyed by id.

## Proven assumptions (verified live)

- Multiple nui-components `View`s can bind to ONE `SessionStore`; a single store
  mutation updates all views. (Two views in two tabs, one append → both render.)
- View-local UI signals (`show_thoughts`, expansion, focus) stay independent
  per view. So shared session state + per-view UI state compose correctly.

## Layers

```text
Registry (module)                  -- the only module-level state
  sessions: { [session_key] = Session }   -- live sessions (incl. the default)
  views:    { [tab_page_id] = View }       -- at most one view per tab
  default_session_key                      -- the shared session
  tab_session: { [tab_page_id] = session_key }  -- which session a tab views

Session (was: most of Controller)  -- one conversation
  store, acp client + session_id, turn/queue/steer/cancel, restore, config
  NO view ownership

View (unchanged)                   -- one tab's panel, bound to a Session.store
  view-local UI signals; on_submit/steer/cancel/... forward to its Session
```

## Refactor of the current `Controller`

`Controller` today conflates Session + View ownership. Split:

- **Session** keeps: `_store`, `_client`, `_session_id`, `_provider_name`,
  `_turn_active`, `_steer_text`, `_restoring`, `_config`, and all the methods
  that act on those (`submit`, `steer`, `cancel`, `respond_permission`,
  `restore`, `show_restore_picker`, `show_config_picker`, `_capture_config`,
  `_build_handlers`, `_on_turn_end`, `start`/connect). It gains nothing
  view-specific.
- **View** is created by the Registry (not the Session) and bound to
  `session.store`. Its `on_*` callbacks forward to the session the tab points at.

The Session's `start()` connects the ACP client + creates the ACP session but no
longer renders a view. Rendering is the Registry's job when a tab opens.

## Registry API (new `registry.lua`)

- `open(tab, opts)` — ensure a view in `tab`. If none, create one bound to the
  tab's session (default if unassigned). Lazily create the default session.
- `close(tab)` — close + drop the tab's view. Session persists.
- `toggle(tab, opts)`.
- `new_session(tab, opts)` — create a fresh Session, point `tab` at it, (re)open
  the view. The previous session keeps running (orphan-friendly).
- `get_view(tab)` / `get_session(tab)`.
- `TabClosed` autocmd → `close(tab)` only. Sessions are NOT destroyed on tab
  close (user chose orphan-keep); they live until `:AgenticReactiveStop` or
  Neovim exit. A future `;;s` picker can re-attach a tab to an orphan.

## Session lifecycle decisions (from review)

- Closing the last view of a non-default session: **keep the session alive**
  (orphan). Recoverable later via a session picker (deferred).
- Session switching UI: **commands only** for now
  (`:AgenticReactiveNewSession`); no in-panel `;;s` switcher yet.

## Multi-tab safety checklist

- Registry tables keyed by `tab_page_id` / session key — not bare module
  globals holding one instance.
- `TabClosed` autocmd filters by the closed tab; validates tab handles.
- Each View already scopes windows via its own renderer; keymaps are
  renderer/buffer-local.
- A Session with views in multiple tabs: a store mutation fans out to all (the
  proven multi-subscriber behavior). One ACP turn drives one shared store, so
  all viewing tabs see the same streaming — correct for "shared session".

## Open questions / risks

- A Session whose views span tabs: focus/`_origin_win` is per-View (fine), but
  the WinClosed teardown in View must close only THAT view, not the session.
  (Already true — View:close is per-instance; just don't let it cancel the ACP
  session.) `Session:stop` (cancel ACP) must be a separate explicit action.
- The `:AgenticReactiveStop` semantics: stop = cancel the ACP session + close
  all its views. Needs the registry to know which views point at a session.
- Provider per session: `new_session` may take a provider; different sessions
  can use different providers. The default session uses `Config.provider`.
