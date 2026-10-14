# TODO

## Upstream blockers

- [ ] Re-enable the TypeScript language server in Nixvim.
  - Disabled in `modules/nixvim/config/plugins/lsp.nix`.
  - Upstream issue: [NixOS/nixpkgs#573730](https://github.com/NixOS/nixpkgs/issues/573730)
  - Merged fix: [NixOS/nixpkgs#572951](https://github.com/NixOS/nixpkgs/pull/572951)
  - Channel status: [nixpkgs PR tracker](https://nixpk.gs/pr-tracker.html?pr=572951)
  - Restore both `ts_ls.enable` and its `nixvim-conf.lsp-format-filter` entry after the fix reaches `nixos-unstable`.

- [ ] Re-enable Zotero.
  - Disabled in `modules/users/manuel/default.nix`.
  - Upstream issue: [NixOS/nixpkgs#568692](https://github.com/NixOS/nixpkgs/issues/568692)
  - Proposed fix: [NixOS/nixpkgs#569006](https://github.com/NixOS/nixpkgs/pull/569006)
  - Restore `zotero` after the fix is merged and reaches `nixos-unstable`.
