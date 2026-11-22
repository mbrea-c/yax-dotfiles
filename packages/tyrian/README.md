# Tyrian

Tyrian selects and generates desktop and ANSI colors. The Cargo workspace has two sibling packages. [`crates/tyrian`](crates/tyrian) contains the library and CLI, and [`crates/tyrian-ui`](crates/tyrian-ui) contains Studio. The built-in default lives in [`gruvbox.json`](crates/tyrian/gruvbox.json). Any preset can use the same JSON format.

```sh
nix run .#tyrian -- default
nix run .#tyrian -- wallpaper wallpaper.jpg > palette.json
nix run .#tyrian -- publish palette.json
nix run .#tyrian -- current
nix run .#tyrian -- caelestia
```

A palette stores the editor and terminal `background`, `foreground`, `accent`, and 16 `ansi` colors. Its `desktop` table contains the resolved Material roles and Caelestia's named colors as hex values, including `surface`, `primary`, `primaryContainer`, and their text colors. Caelestia, GTK, Qt, and Studio’s desktop preview use these saved roles. A native Caelestia preset keeps its supplied values on import.

Wallpaper and single-color palettes also store `seeds`, an array of hex colors in selection order. The first is the source for the desktop’s Material 3 Tonal Spot scheme. Every seed is available to the ANSI anchor matcher. Authored presets and older palettes can omit this field. When loading an older or incomplete palette, Tyrian fills missing desktop roles using its first seed or, if none is recorded, its accent. Explicit desktop colors take precedence. The next publish or sync of a saved selection writes the expanded JSON.

The CLI and explorer share the Rust Material Color Utilities generator for desktop roles and use `bevy_color` for ANSI color-space conversions, OKLab distances, and relative luminance.

`wallpaper` defaults to dark mode and accepts `--light`. ImageMagick downsamples the image to 32 × 32 pixels. Similar colors are merged in OKLab. The cluster covering the most pixels is the first seed. Each subsequent pick maximizes `sqrt(coverage) × distance to the nearest selected seed`, up to six distinct seeds. This lets a small highlight stand out among larger, similar regions.

Each pure sRGB ANSI anchor (red, green, yellow, blue, magenta or cyan) chooses its nearest seed by Euclidean OKLab distance. Normal shades aim for 4.8:1 contrast against the generated background, then favor the closest displayable shade to that seed. A readable seed inside the limits is an exact match. To make low-contrast seeds legible, lightness can move past the seed, and chroma can decrease further if the shade would fall outside sRGB. The defaults allow ±15° hue, up to 64% of each anchor’s starting OKLCH chroma, and ±0.46 lightness. Even a gray image retains at least 36% of each family's anchor chroma. With stricter limits the contrast target may be unreachable.

Bright shades start from the normal color and seek more contrast against the background within the same bounds. Both rows can coincide when the search finds no more legible shade.

Background and foreground have their own slightly tinted anchors for each mode. The background follows the dominant seed. The foreground follows the seed closest in OKLab to a muted warm gray in dark mode (`#b6b5ad`) or a charcoal in light mode (`#414048`). Both borrow the seed's hue at a lightness suitable for the role. The generator keeps at least 7:1 between text and background within the selected limits.

| Role | Maximum hue | Maximum chroma | Maximum lightness |
| --- | ---: | ---: | ---: |
| ANSI | 15° | 64% of the anchor | 0.46 |
| Background | 180° | 0.04 | 0.03 |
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

Home Manager exposes the same fields under `kiln.tyrian.paletteLimits`. Wallpaper events, `tyrian wallpaper`, and Studio use these settings. Studio reads them at launch and uses them when you reset a role's sliders.

For one generation, override any group with `--ansi H,C,L`, `--background H,C,L`, or `--foreground H,C,L`. Use `15,64%,0.46` for an anchor-relative chroma allowance or `15,0.12,0.45` for a fixed OKLCH distance. For example, `tyrian wallpaper firewatch.jpg --ansi 18,0.15,0.32 --background 180,0.04,0.02` keeps the wallpaper's olive background dark while leaving more room for the ANSI shades.

Home Manager sets the default once with `kiln.tyrian.defaultPalette` and installs it as `$XDG_CONFIG_HOME/tyrian/default.json`. `tyrian default` reads that file and falls back to the bundled Gruvbox preset. `tyrian current` first looks for `$XDG_STATE_HOME/tyrian/active.json`, then the legacy `palette/active.json` in the same state directory, then the default.

### Applying a palette

Tyrian accepts two [triggers](crates/tyrian/src/triggers/mod.rs). `tyrian event wallpaper IMAGE [THUMBNAIL]` follows the displayed wallpaper when enabled. `tyrian event scheme PALETTE.json`, `tyrian publish PALETTE.json`, and Studio’s **Apply palette** all select a specific scheme. Both CLI forms accept `-` for a scheme on standard input.

The [actions](crates/tyrian/src/actions/mod.rs) commit the selection under a lock, then reload Neovim, reload Kitty, render Caelestia, and run any additional publish hooks. Kitty and Caelestia use their installed adapters. Tyrian attempts every client refresh and reports errors together.

- The local Nixvim plugin installs the native `:colorscheme tyrian`. Each opted-in editor advertises its Unix RPC address under `$XDG_RUNTIME_DIR/tyrian/nvim` (under the state directory if no runtime directory is set). Publishing asks each editor to run that same colorscheme command. Highlight modules receive named and numbered color objects. For example, `colors.red:lightened(0.3):saturated(0.3)` derives an error shade, and `:out()` gives its hex value.
- Kitty uses a native `geninclude` that runs `tyrian kitty` for its foreground, background, cursor, and 16 ANSI colors. Home Manager installs a reload hook in `$XDG_CONFIG_HOME/tyrian/after-publish.d/` that sends `SIGUSR1` to the user's Kitty instances. Tyrian runs executable files in this directory after publishing.

### Following Caelestia wallpapers

Enable **Follow wallpaper** in the running Studio or run `tyrian follow-wallpaper on`. Tyrian immediately samples the current Caelestia wallpaper and follows subsequent selections, including EUMETSAT updates. It keeps the active palette's light or dark mode. Animated videos use Caelestia's thumbnail. With no wallpaper yet, the current palette stays active until the first selection.

Choosing a palette in Studio, publishing a JSON file, or choosing a built-in Caelestia preset pins that palette across wallpaper changes and restarts. `tyrian follow-wallpaper off` pins the current colors. Running `tyrian follow-wallpaper` prints the effective setting.

The Rust schema for `config.json` and the generation defaults for the CLI and Studio live in [`config.rs`](crates/tyrian/src/config.rs).

The declarative default is `kiln.tyrian.followWallpaper` (initially `false`). Standalone installations can set `{"followWallpaper": true}` in `$XDG_CONFIG_HOME/tyrian/config.json`. Run `tyrian follow-wallpaper config` to discard a runtime choice and use the configured default again.

The desktop integration forwards Caelestia's wallpaper hook to Tyrian. Its native scheme picker passes the resolved preset colors to Tyrian. Selecting **dynamic** enables wallpaper following. At session startup and after each publish, the same Caelestia CLI adapter exports the current palette to one native entry named `tyrian`, updates `$XDG_STATE_HOME/caelestia/scheme.json`, and runs Caelestia's theme renderer. GTK 3/4 use its stylesheets. The Qt 5 and Qt 6 control-center plugins use Fusion with the matching palette written into each plugin's watched configuration directory. Kitty and Neovim continue to read Tyrian directly.

`tyrian caelestia` prints the Material roles and terminal colors for inspection. `tyrian sync` replays the current selection to the configured clients.

## Tyrian Studio

`tyrian-ui` is a separate workspace package. It generates a self-contained browser preview with the configured default and five sample palettes from the Rust generator. Switch between editor, terminal, and desktop scenes, or use **Import palette** to load a JSON file. Click a swatch to copy its hex value. For a generated palette, **Wallpaper analysis** shows seed selection order, coverage and separation, then the nearest seed and the measured hue, chroma, lightness and contrast of both ANSI shades.

```sh
nix run .#tyrian-ui > preview.html
nix run .#tyrian-ui -- palette.json > preview.html
```

The served explorer opens with your current palette. You can preview and adjust colors before applying them. For wallpaper upload, launch `nix run .#tyrian-ui -- --serve` and open the printed loopback URL. Select light or dark, then choose **Load wallpaper**. The browser downsamples the image locally and sends the 32 × 32 RGB sample to the shared Rust generator. You can also open images directly with `tyrian-ui --serve --wallpaper firewatch.jpg --light-wallpaper dune/night.jpg`. The same three limit flags apply to subsequent wallpaper arguments.

Under **Wallpaper analysis → Maximum shift from each anchor**, choose **ANSI colors**, **Background**, or **Foreground**. Hue is measured in degrees. The ANSI saturation slider defaults to a percentage of each anchor’s chroma. Background and foreground default to absolute OKLCH chroma distances. Brightness uses OKLCH lightness on a 0–1 scale. Zero locks a coordinate to the precision of 8-bit RGB. Setting all three to zero reproduces that role's exact anchor. **Reset selected limits** restores only the selected role's defaults. The analysis shows which seeds supplied the background and text, how far they moved, and the measured contrast.

Open `preview.html` in a browser for JSON import and previews as a standalone file. To generate it with Cargo, run `cargo run -p tyrian-ui -- > preview.html` from this directory.

From this directory, run `cargo test --workspace --locked`. Native Cargo builds expect `magick` on the PATH. The Nix package supplies it.
