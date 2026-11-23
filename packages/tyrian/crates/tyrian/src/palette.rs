use crate::{QuantizedRgb, desktop};
use bevy_color::Oklcha;
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    fs::File,
    io::{self, BufReader},
    path::Path,
};

pub fn read_palette(path: &Path) -> io::Result<Palette> {
    Ok(serde_json::from_reader(BufReader::new(File::open(path)?))?)
}

pub fn default_palette() -> Result<Palette, serde_json::Error> {
    serde_json::from_str(include_str!("../gruvbox.json"))
}

#[derive(Clone, Copy, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Mode {
    Dark,
    Light,
}

pub(crate) const MIN_EDITOR_TINT_CHROMA: f32 = 0.012;

/// Coordinated editor surfaces for wallpaper-generated palettes.
#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct EditorColors {
    pub gutter: QuantizedRgb,
    pub panel: QuantizedRgb,
    pub edge: QuantizedRgb,
}

impl EditorColors {
    pub(crate) fn tinted(
        background: QuantizedRgb,
        foreground: QuantizedRgb,
        tint: QuantizedRgb,
    ) -> Self {
        let tint = Oklcha::from(tint);
        let toward = if tint.chroma >= MIN_EDITOR_TINT_CHROMA {
            QuantizedRgb::from_oklch_gamut_mapped(Oklcha::lch(
                Oklcha::from(foreground).lightness,
                tint.chroma.clamp(0.028, 0.055),
                tint.hue,
            ))
        } else {
            foreground
        };
        Self {
            gutter: background.mix(toward, 0.055),
            panel: background.mix(toward, 0.115),
            edge: background.mix(toward, 0.32),
        }
    }
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(try_from = "PaletteFile")]
pub struct Palette {
    pub name: String,
    pub mode: Mode,
    pub background: QuantizedRgb,
    pub foreground: QuantizedRgb,
    pub accent: QuantizedRgb,
    pub ansi: [QuantizedRgb; 16],
    pub desktop: BTreeMap<String, QuantizedRgb>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub seeds: Vec<QuantizedRgb>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct PaletteFile {
    name: String,
    mode: Mode,
    background: QuantizedRgb,
    foreground: QuantizedRgb,
    accent: QuantizedRgb,
    ansi: [QuantizedRgb; 16],
    #[serde(default)]
    desktop: BTreeMap<String, QuantizedRgb>,
    // Accept palettes written by the Studio build that persisted editor surfaces.
    #[serde(default, rename = "editor")]
    _editor: Option<EditorColors>,
    #[serde(default)]
    seeds: Vec<QuantizedRgb>,
}

impl TryFrom<PaletteFile> for Palette {
    type Error = String;

    fn try_from(file: PaletteFile) -> Result<Self, Self::Error> {
        for name in file.desktop.keys() {
            if !name.starts_with(|c: char| c.is_ascii_alphabetic())
                || !name.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'_')
                || name
                    .strip_prefix("term")
                    .is_some_and(|n| !n.is_empty() && n.bytes().all(|c| c.is_ascii_digit()))
            {
                return Err(format!("invalid desktop color role {name:?}"));
            }
        }
        let seed = file.seeds.first().copied().unwrap_or(file.accent);
        Ok(Self {
            name: file.name,
            mode: file.mode,
            background: file.background,
            foreground: file.foreground,
            accent: file.accent,
            ansi: file.ansi,
            desktop: desktop::complete(file.desktop, seed, file.mode),
            seeds: file.seeds,
        })
    }
}

impl Palette {
    /// Include derived surfaces for editor and Studio consumers.
    pub fn editor_view(&self) -> impl Serialize + '_ {
        #[derive(Serialize)]
        struct EditorView<'a> {
            #[serde(flatten)]
            palette: &'a Palette,
            #[serde(skip_serializing_if = "Option::is_none")]
            editor: Option<EditorColors>,
        }
        EditorView {
            palette: self,
            editor: self
                .seeds
                .first()
                .map(|seed| EditorColors::tinted(self.background, self.foreground, *seed)),
        }
    }

    pub(crate) fn serialize_editor_view<S: serde::Serializer>(
        &self,
        serializer: S,
    ) -> Result<S::Ok, S::Error> {
        self.editor_view().serialize(serializer)
    }

    pub fn wallpaper(seed: QuantizedRgb, mode: Mode) -> Self {
        crate::analyze_seed(seed, mode).palette
    }

    pub fn write_kitty(&self, mut out: impl std::io::Write) -> std::io::Result<()> {
        writeln!(out, "foreground {}", String::from(self.foreground))?;
        writeln!(out, "background {}", String::from(self.background))?;
        writeln!(out, "cursor {}", String::from(self.foreground))?;
        writeln!(out, "cursor_text_color background")?;
        for (slot, color) in self.ansi.iter().enumerate() {
            writeln!(out, "color{slot} {}", String::from(*color))?;
        }
        Ok(())
    }

    pub fn caelestia(&self) -> serde_json::Value {
        let mut colors = self.desktop.clone();
        for (slot, color) in self.ansi.iter().enumerate() {
            colors.insert(format!("term{slot}"), *color);
        }
        let colors: BTreeMap<_, _> = colors
            .into_iter()
            .map(|(name, color)| (name, String::from(color)[1..].to_owned()))
            .collect();
        serde_json::json!({
            "name": self.name,
            "mode": self.mode,
            "flavour": "default",
            "variant": "tonalspot",
            "colours": colors,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wallpaper_keeps_text_readable_and_default_ansi_families_distinct() {
        for seed in [
            QuantizedRgb(128, 128, 128),
            QuantizedRgb(24, 90, 220),
            QuantizedRgb(245, 80, 10),
        ] {
            for mode in [Mode::Dark, Mode::Light] {
                let palette = Palette::wallpaper(seed, mode);
                assert!(palette.foreground.contrast(palette.background) >= 4.5);
                assert!(palette.accent.contrast(palette.background) >= 4.5);
                for row in [&palette.ansi[1..7], &palette.ansi[9..15]] {
                    for (i, color) in row.iter().enumerate() {
                        assert!(!row[..i].contains(color));
                    }
                }
            }
        }
    }

    #[test]
    fn editor_view_round_trips_without_persisting_the_editor_field() {
        let palette = Palette::wallpaper(QuantizedRgb(60, 100, 140), Mode::Dark);
        let view = serde_json::to_value(palette.editor_view()).unwrap();
        assert!(view["editor"]["panel"].is_string());
        let from_view: Palette = serde_json::from_value(view.clone()).unwrap();
        let saved = serde_json::to_value(&from_view).unwrap();
        assert!(saved.get("editor").is_none());
        let restored: Palette = serde_json::from_value(saved).unwrap();
        assert_eq!(serde_json::to_value(restored.editor_view()).unwrap(), view);
    }

    #[test]
    fn tonal_spot_uses_the_recorded_seed_before_the_terminal_accent() {
        let mut file: serde_json::Value =
            serde_json::from_str(include_str!("../gruvbox.json")).unwrap();
        file.as_object_mut().unwrap().remove("desktop");
        file["seeds"] = serde_json::json!(["#817d79", "#443399"]);
        for (mode, primary) in [("dark", "e1c387"), ("light", "765b1a")] {
            file["mode"] = mode.into();
            let palette: Palette = serde_json::from_value(file.clone()).unwrap();
            assert_eq!(palette.caelestia()["colours"]["primary"], primary);
            assert_eq!(
                serde_json::to_value(&palette).unwrap()["seeds"],
                file["seeds"]
            );
        }
    }

    #[test]
    fn reading_a_palette_completes_missing_roles_and_preserves_supplied_values() {
        let mut legacy: serde_json::Value =
            serde_json::from_str(include_str!("../gruvbox.json")).unwrap();
        legacy.as_object_mut().unwrap().remove("desktop");
        let palette: Palette = serde_json::from_value(legacy.clone()).unwrap();
        assert!(palette.seeds.is_empty());
        assert_eq!(palette.ansi[1], QuantizedRgb(251, 73, 52));
        let generated = &palette.desktop;
        assert_ne!(generated["secondary"], palette.ansi[6]);
        assert!(generated["onPrimary"].contrast(generated["primary"]) >= 4.5);

        legacy["desktop"] = serde_json::json!({"secondary":"#123456", "vendorRole":"#abcdef"});
        let palette: Palette = serde_json::from_value(legacy).unwrap();
        let stored = serde_json::to_value(&palette).unwrap();
        let restored: Palette = serde_json::from_value(stored.clone()).unwrap();
        assert_eq!(serde_json::to_value(&restored).unwrap(), stored);
        assert!(stored.get("seeds").is_none());
        let export = restored.caelestia();
        assert_eq!(export["colours"]["term1"], "fb4934");
        assert_eq!(export["colours"]["secondary"], "123456");
        assert_eq!(export["colours"]["vendorRole"], "abcdef");
        assert_eq!(restored.desktop["surface"], generated["surface"]);
    }
}
