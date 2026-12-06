# Tyrian

Tyrian selects and generates desktop and ANSI colors. The Cargo workspace has two sibling packages. [`crates/tyrian`](crates/tyrian) contains the library and CLI, and [`crates/tyrian-ui`](crates/tyrian-ui) contains Studio. The flake exports `nixvim`, `tyrian`, and `tyrian-ui` for `x86_64-linux` and `aarch64-darwin`.

From the dotfiles root, prepare the flake once for these commands.

```sh
ref=$(./yax flake-ref)
nix run "$ref#tyrian" -- default
nix run "$ref#tyrian" -- wallpaper wallpaper.jpg > palette.json
nix run "$ref#tyrian" -- publish palette.json
nix run "$ref#tyrian" -- current
nix run "$ref#tyrian" -- caelestia
```

A palette stores the editor and terminal `background`, `foreground`, `accent`, and 16 `ansi` colors. The `editor` table stores the resolved `gutter`, `panel`, and `edge` colors used by Neovim and Studio. Its `desktop` table contains the resolved Material roles and Caelestia's named colors as hex values, including `surface`, `primary`, `primaryContainer`, and their text colors. Caelestia, GTK, Qt, and Studio’s desktop preview use these saved roles. A native Caelestia preset keeps its supplied values on import.

Wallpaper and single-color palettes also store `seeds`, an array of hex colors in selection order. The first is the source for the desktop’s Material 3 Tonal Spot scheme. Every seed is available to the ANSI anchor matcher. Older saved palettes can omit this field. When loading an older or incomplete palette, Tyrian fills missing desktop roles using its first seed or, if none is recorded, its accent. Missing editor roles are derived from background and foreground with a tint from the first seed when present. Supplied editor and desktop roles take precedence. The next publish or sync of a saved selection writes the expanded JSON.

The CLI and explorer share the Rust Material Color Utilities generator for desktop roles and use `bevy_color` for ANSI color-space conversions, OKLab distances, and relative luminance.

`wallpaper` defaults to dark mode and accepts `--light`. ImageMagick downsamples the image to 32 × 32 pixels. Similar colors are merged in OKLab. The cluster covering the most pixels is the first seed. Each subsequent pick maximizes `sqrt(coverage) × distance to the nearest selected seed`, up to six distinct seeds. This lets a small highlight stand out among larger, similar regions.

The [reference palette](crates/tyrian/src/wallpaper/reference.rs) gives each ANSI family a preferred hue, lightness, and chroma for dark and light mode. [ANSI adaptation](crates/tyrian/src/wallpaper/ansi.rs) weights each seed by hue fit, chroma, and coverage. A compatible seed has the most influence on hue and a smaller influence on tone and chroma. Neutral or incompatible seeds leave the reference in place. Normal shades aim for at least 4.8:1 against the generated background. Bright shades keep the same family and seek extra contrast. Both rows obey the same limits from the reference color and can coincide with tight limits.

The dominant seed tints the background and foreground within their own limits. The generator aims for a 7:1 text contrast and derives the muted ANSI neutral used for comments and gutters from the two surfaces at 3.5:1.

[Accent selection](crates/tyrian/src/wallpaper/accent.rs) requires at least 3% image coverage and 0.04 OKLCH chroma. It pairs each eligible seed with a rendered ANSI shade within 35° and at least 4.5:1 contrast. The score multiplies square-root coverage and hue fit by the sum of retained chroma and 0.65 times the chromatic distance from the dominant seed. A seed can earn up to 20% more when its hue differs from a coherent group of other seeds. Tyrian weights that group by coverage and chroma. A small chroma boost is applied only if it fits the anchor bounds, keeps the color readable, and avoids crowding its neighbors. If nothing qualifies, the editor accent borrows a quiet tint from the dominant seed when it has enough chroma. A neutral image uses the blue reference. `tyrian current` includes the same `editor` colors that are stored when the palette is published. Caelestia's Material palette uses the dominant seed.

| Role | Maximum hue | Maximum chroma | Maximum lightness |
| --- | ---: | ---: | ---: |
| ANSI | 15° | 64% of the anchor | 0.46 |
| Background | 180° | 0.02 | 0.015 |
| Foreground | 65° | 0.03 | 0.04 |

Set persistent limits in `$XDG_CONFIG_HOME/tyrian/config.json`. For example, this changes the ANSI chroma allowance and the background hue allowance. Omitted coordinates inherit the defaults for their own role.

```json
{
  "paletteLimits": {
    "ansi": { "chroma": "55%" },
    "background": { "hue": 120 }
  }
}
```

Home Manager exposes the same fields under `programs.tyrian.config.paletteLimits`. Wallpaper events, `tyrian wallpaper`, and Studio use these settings. Studio reads them at launch and uses them when you reset a role's sliders.

For one generation, override any group with `--ansi H,C,L`, `--background H,C,L`, or `--foreground H,C,L`. Use `15,64%,0.46` for an anchor-relative chroma allowance or `15,0.12,0.45` for a fixed OKLCH distance. For example, `tyrian wallpaper firewatch.jpg --ansi 18,0.15,0.32 --background 180,0.04,0.02` keeps the wallpaper's olive background dark while leaving more room for the ANSI shades.

### Named palettes

Run `tyrian schemes` to list available names. `tyrian select catppuccin-frappe` pins a resolved palette and refreshes clients. Both Linux and macOS can use named palettes with wallpaper following disabled (the default).

Add partial palettes to `$XDG_CONFIG_HOME/tyrian/config.json` (normally `~/.config/tyrian/config.json`). Each key is a name accepted by `select`. For example:

```json
{
  "defaultScheme": "dusk",
  "palettes": {
    "dusk": {
      "seeds": ["#8877aa", "#dba574"],
      "background": "#21202a",
      "ansi": [null, "#e18278"],
      "editor": { "panel": "#2c2835" },
      "desktop": { "primary": "#cab4e9" }
    }
  }
}
```

Only `seeds` is required. Each entry can be a hex color (weight 1) or an object such as `{"color":"#ca9ee6","weight":4}`. Weights are positive, finite, relative numbers. Doubling all of them gives the same result. Tyrian uses their shares as coverage for ANSI matching and accent selection. The highest-weight seed provides the default surface tint. Ties follow declaration order.

An explicit `background` anchors desktop surfaces, and an explicit `foreground` anchors desktop text. Each omitted endpoint uses Material’s generated color. For authored presets, Tyrian maps Material’s surface lightness steps between those endpoints in OKLab. Weighted seeds gently tint intermediate shades. A supplied ANSI bright black can anchor a middle shade when it is muted and falls between the endpoints. Raised panels and the primary container use this ramp. The palette's accent sets the primary control color. The secondary uses its hue with reduced chroma. A single contrasting seed supplies a muted tertiary for charts, separated from secondary in lightness. With no contrasting seed, Tyrian derives a companion hue from the primary. Explicit gray accents with gray seeds use lightness to separate the two marks. Supplied ANSI slots also provide named desktop colors such as red, green, and yellow. Individual `desktop` overrides take precedence.

The mode defaults to `dark`. You can also supply a display `name` and individual `editor` roles. Use `null` or omit trailing ANSI slots to generate them. Resolved snapshots store the final colors and ranked hex seeds. Edit weights in the named preset and select it again to regenerate a pinned palette.

The bundled [Gruvbox Dark Medium](crates/tyrian/gruvbox.json) preserves this repo’s terminal colors. [Catppuccin Frappé](crates/tyrian/catppuccin-frappe.json) uses the Catppuccin Kitty theme’s terminal colors and mauve as its accent. Both generate their desktop roles from seeds. A config entry can replace a built-in by using the same key.

The `pkg::modules::misc::tyrian::Tyrian` module makes the module available in this repo. A separate Home Manager flake can import `inputs.yax-dotfiles.homeManagerModules.tyrian`. Enable it and choose a default in your home configuration:

```nix
programs.tyrian = {
  enable = true;
  config.defaultScheme = "catppuccin-frappe";
};
```

Enabling Tyrian installs the CLI and Studio and writes `programs.tyrian.config` directly to `tyrian/config.json`. `tyrian default` resolves the named palette or uses `gruvbox` when the name is omitted. An explicit selection takes precedence over the default and survives restarts.

To migrate an old `default.json`, put its colors and at least one seed under `palettes.<name>` and set `defaultScheme` to that name.

### Application config targets

An app module can import a writable fragment and declare its contents in `programs.tyrian.config.targets`. For example, the Zathura module sets the two page recoloring endpoints from the active palette. Zathura’s own recolor toggle still controls when it uses them.

```nix
{ config, lib, ... }:
let
  color = config.lib.tyrian.color;
in
{
  programs.zathura.extraConfig = "include tyrian";
  programs.tyrian.config.targets.zathura = {
    path = "${config.xdg.configHome}/zathura/tyrian";
    text = lib.generators.toKeyValue { mkKeyValue = k: v: ''set ${k} "${v}"''; } {
      default-bg = color "background";
      default-fg = color "foreground";
      recolor-lightcolor = color "background";
      recolor-darkcolor = color "foreground";
    };
  };
}
```

The helper emits a literal placeholder such as `@tyrian(ansi.1)@`. Tyrian substitutes a six-digit `#rrggbb` at runtime. Roles include `background`, `foreground`, `accent`, `ansi.0` through `ansi.15`, and named `editor.*` and `desktop.*` colors. Use `tyrian current` to inspect their values. Each target needs its own absolute file path. Home Manager owns the importing config and Tyrian owns the fragment.

An optional `onChange` array contains an executable followed by its literal arguments. Tyrian checks the templates before saving a selection, atomically replaces changed files, then runs their reload commands. Home Manager runs `tyrian sync --targets-only` after linking the config, so a new install starts with the configured default. An explicit `tyrian sync` retries reloads even when a file already has the desired contents.

### Applying a palette

Tyrian accepts two [triggers](crates/tyrian/src/triggers/mod.rs). `tyrian event wallpaper IMAGE [THUMBNAIL]` follows the displayed wallpaper when enabled. `tyrian event scheme PALETTE.json`, `tyrian publish PALETTE.json`, and Studio’s **Apply palette** all select a specific scheme. Both CLI forms accept `-` for a scheme on standard input.

The [actions](crates/tyrian/src/actions/mod.rs) commit the selection and install target files under a lock, then notify targets, reload Neovim, reload Kitty, render Caelestia, and run any additional publish hooks. Kitty and Caelestia use their installed adapters. Tyrian attempts every client refresh and reports errors together.

- The local Nixvim plugin installs the native `:colorscheme tyrian`. Each opted-in editor advertises its Unix RPC address under `$XDG_RUNTIME_DIR/tyrian/nvim` (under the state directory if no runtime directory is set). Publishing asks each editor to run that same colorscheme command. Highlight modules receive named and numbered color objects. For example, `colors.red:lightened(0.3):saturated(0.3)` derives an error shade, and `:out()` gives its hex value.
- Kitty uses a native `geninclude` that runs `tyrian kitty` for its foreground, background, cursor, and 16 ANSI colors. Home Manager installs a reload hook in `$XDG_CONFIG_HOME/tyrian/after-publish.d/` that sends `SIGUSR1` to the user's Kitty instances. Tyrian runs executable files in this directory after publishing.

### Following Caelestia wallpapers

Enable **Follow wallpaper** in the running Studio or run `tyrian follow-wallpaper on`. Tyrian immediately samples the current Caelestia wallpaper and follows subsequent selections, including EUMETSAT updates. It keeps the active palette's light or dark mode. Animated videos use Caelestia's thumbnail. With no wallpaper yet, the current palette stays active until the first selection.

Choosing a palette in Studio, publishing a JSON file, or choosing a built-in Caelestia preset pins that palette across wallpaper changes and restarts. `tyrian follow-wallpaper off` pins the current colors. Running `tyrian follow-wallpaper` prints the effective setting.

The Rust schema for `config.json` and the generation defaults for the CLI and Studio live in [`config/mod.rs`](crates/tyrian/src/config/mod.rs).

The declarative default is `programs.tyrian.config.followWallpaper` (initially `false`). Standalone installations can set `{"followWallpaper": true}` in `$XDG_CONFIG_HOME/tyrian/config.json`. Run `tyrian follow-wallpaper config` to discard a runtime choice and use the configured default again.

The desktop integration forwards Caelestia's wallpaper hook to Tyrian. Its native scheme picker passes the resolved preset colors to Tyrian. Selecting **dynamic** enables wallpaper following. At session startup and after each publish, the same Caelestia CLI adapter exports the current palette to one native entry named `tyrian`, updates `$XDG_STATE_HOME/caelestia/scheme.json`, and runs Caelestia's theme renderer. GTK 3/4 use its stylesheets. The Qt 5 and Qt 6 control-center plugins use Fusion with the matching palette written into each plugin's watched configuration directory. Kitty and Neovim continue to read Tyrian directly.

`tyrian caelestia` prints the Material roles and terminal colors for inspection. `tyrian sync` replays the current selection to the configured clients.

## Tyrian Studio

`tyrian-ui` is a separate workspace package. It generates a self-contained browser preview with the configured default and five sample palettes from the Rust generator. Switch between editor, terminal, and desktop scenes, or use **Import palette** to load a JSON file. Click a swatch to copy its hex value. For a generated palette, **How this palette was made** walks through seed extraction and the base colors. Choose an ANSI family to see its reference, matching seed, mixed target, and output shades. The accent step shows the winning path or reference fallback, with candidate scores in an expandable table.

```sh
ref=$(./yax flake-ref)
nix run "$ref#tyrian-ui" > preview.html
nix run "$ref#tyrian-ui" -- palette.json > preview.html
```

The served explorer opens with your current palette. You can preview and adjust colors before applying them. For wallpaper upload, launch `nix run "$ref#tyrian-ui" -- --serve` and open the printed loopback URL. Select light or dark, then choose **Load wallpaper**. The browser downsamples the image locally and sends the 32 × 32 RGB sample to the shared Rust generator. You can also open images directly with `tyrian-ui --serve --wallpaper firewatch.jpg --light-wallpaper dune/night.jpg`. The same three limit flags apply to subsequent wallpaper arguments.

Under **How this palette was made → Experiment with the limits**, choose **ANSI colors**, **Background**, or **Foreground**. Hue is measured in degrees. The ANSI saturation slider defaults to a percentage of each anchor’s chroma. Background and foreground default to absolute OKLCH chroma distances. Brightness uses OKLCH lightness on a 0–1 scale. Zero locks a coordinate to the precision of 8-bit RGB. Setting all three to zero reproduces that role's exact anchor. **Reset selected limits** restores only the selected role's defaults. The analysis shows how far the background and text moved toward the dominant seed and their measured contrast.

Open `preview.html` in a browser for JSON import and previews as a standalone file. To generate it with Cargo, run `cargo run -p tyrian-ui -- > preview.html` from this directory.

From this directory, run `cargo test --workspace --locked`. Native Cargo builds expect `magick` on the PATH. The Nix package supplies it.
