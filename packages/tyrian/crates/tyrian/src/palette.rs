use crate::{QuantizedRgb, config::PartialPalette, desktop};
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

#[derive(Clone, Copy, Debug, Default, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Mode {
    #[default]
    Dark,
    Light,
}

pub(crate) const MIN_EDITOR_TINT_CHROMA: f32 = 0.012;

/// A resolved palette uses RGB values. In an authored palette each role is optional.
#[derive(Clone, Copy, Debug, Default, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct EditorColors<T = QuantizedRgb> {
    pub gutter: T,
    pub panel: T,
    pub edge: T,
}

pub(crate) type EditorOverrides = EditorColors<Option<QuantizedRgb>>;

impl EditorOverrides {
    pub(crate) fn resolve(
        self,
        background: QuantizedRgb,
        foreground: QuantizedRgb,
        seed: Option<QuantizedRgb>,
    ) -> EditorColors {
        let toward = match seed.map(Oklcha::from) {
            Some(tint) if tint.chroma >= MIN_EDITOR_TINT_CHROMA => {
                QuantizedRgb::from_oklch_gamut_mapped(Oklcha::lch(
                    Oklcha::from(foreground).lightness,
                    tint.chroma.clamp(0.028, 0.055),
                    tint.hue,
                ))
            }
            _ => foreground,
        };
        EditorColors {
            gutter: self.gutter.unwrap_or_else(|| background.mix(toward, 0.055)),
            panel: self.panel.unwrap_or_else(|| background.mix(toward, 0.115)),
            edge: self.edge.unwrap_or_else(|| background.mix(toward, 0.32)),
        }
    }
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(try_from = "PartialPalette")]
pub struct Palette {
    pub name: String,
    pub mode: Mode,
    pub background: QuantizedRgb,
    pub foreground: QuantizedRgb,
    pub accent: QuantizedRgb,
    pub ansi: [QuantizedRgb; 16],
    pub desktop: BTreeMap<String, QuantizedRgb>,
    pub editor: EditorColors,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub seeds: Vec<QuantizedRgb>,
}

pub(crate) fn validate_desktop_roles(roles: &BTreeMap<String, QuantizedRgb>) -> Result<(), String> {
    for name in roles.keys() {
        if !name.starts_with(|c: char| c.is_ascii_alphabetic())
            || !name.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'_')
            || name
                .strip_prefix("term")
                .is_some_and(|n| !n.is_empty() && n.bytes().all(|c| c.is_ascii_digit()))
        {
            return Err(format!("invalid desktop color role {name:?}"));
        }
    }
    Ok(())
}

// Published snapshots require the terminal palette. Older snapshots can omit derived roles.
impl TryFrom<PartialPalette> for Palette {
    type Error = String;

    fn try_from(mut input: PartialPalette) -> Result<Self, Self::Error> {
        let name = input.name.take().ok_or("palette is missing name")?;
        let mode = input.mode.ok_or("palette is missing mode")?;
        let background = input.background.ok_or("palette is missing background")?;
        let foreground = input.foreground.ok_or("palette is missing foreground")?;
        let accent = input.accent.ok_or("palette is missing accent")?;
        let ansi = input
            .ansi
            .iter()
            .copied()
            .collect::<Option<Vec<_>>>()
            .and_then(|colors| colors.try_into().ok())
            .ok_or("a published palette requires all 16 ANSI colors")?;
        if input.has_weighted_seeds() {
            return input.resolve(&name, Default::default());
        }
        validate_desktop_roles(&input.desktop)?;
        let seeds: Vec<_> = input.seeds.iter().map(|entry| entry.color).collect();
        let seed = seeds.first().copied();
        Ok(Self {
            name,
            mode,
            background,
            foreground,
            accent,
            ansi,
            desktop: desktop::complete(input.desktop, seed.unwrap_or(accent), mode),
            editor: input
                .editor
                .unwrap_or_default()
                .resolve(background, foreground, seed),
            seeds,
        })
    }
}

impl Palette {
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
    fn stored_editor_roles_override_generated_defaults_individually() {
        let palette = Palette::wallpaper(QuantizedRgb(60, 100, 140), Mode::Dark);
        let mut saved = serde_json::to_value(&palette).unwrap();
        let mut expected = saved.clone();
        expected["editor"]["panel"] = "#123456".into();
        saved["editor"] = serde_json::json!({"panel": "#123456"});
        let restored: Palette = serde_json::from_value(saved).unwrap();
        assert_eq!(serde_json::to_value(&restored).unwrap(), expected);
        let round_trip: Palette = serde_json::from_value(expected.clone()).unwrap();
        assert_eq!(serde_json::to_value(round_trip).unwrap(), expected);
    }

    #[test]
    fn importing_a_snapshot_requires_its_terminal_colors() {
        let mut input: serde_json::Value =
            serde_json::from_str(include_str!("../gruvbox.json")).unwrap();
        input["ansi"][1] = serde_json::Value::Null;
        assert!(serde_json::from_value::<Palette>(input.clone()).is_err());
        input["ansi"][1] = "#fb4934".into();
        input.as_object_mut().unwrap().remove("foreground");
        assert!(serde_json::from_value::<Palette>(input).is_err());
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
        legacy.as_object_mut().unwrap().remove("seeds");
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
