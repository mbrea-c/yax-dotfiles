//! Named, seed-based palettes in config.json. Resolved snapshots still use Palette.

use super::{Config, PaletteLimits};
use crate::{
    Mode, Palette, QuantizedRgb,
    palette::{EditorOverrides, validate_desktop_roles},
    wallpaper,
};
use serde::Deserialize;
use std::{
    collections::{BTreeMap, BTreeSet},
    io,
};

const GRUVBOX: &str = include_str!("../../gruvbox.json");
const BUILTINS: &[(&str, &str)] = &[
    ("gruvbox", GRUVBOX),
    (
        "catppuccin-frappe",
        include_str!("../../catppuccin-frappe.json"),
    ),
];

/// Relative prominence in a named palette. A bare hex color carries one unit.
#[derive(Clone, Copy, Debug)]
pub(crate) struct AuthoredSeed {
    pub color: QuantizedRgb,
    weight: Option<f64>,
}

impl AuthoredSeed {
    pub(crate) fn weight(self) -> f64 {
        self.weight.unwrap_or(1.0)
    }
}

impl<'de> Deserialize<'de> for AuthoredSeed {
    fn deserialize<D: serde::Deserializer<'de>>(input: D) -> Result<Self, D::Error> {
        #[derive(Deserialize)]
        #[serde(untagged, deny_unknown_fields)]
        enum Entry {
            Color(QuantizedRgb),
            Weighted { color: QuantizedRgb, weight: f64 },
        }
        match Entry::deserialize(input)? {
            Entry::Color(color) => Ok(Self {
                color,
                weight: None,
            }),
            Entry::Weighted { color, weight } if weight.is_finite() && weight > 0.0 => Ok(Self {
                color,
                weight: Some(weight),
            }),
            Entry::Weighted { .. } => Err(serde::de::Error::custom(
                "seed weight must be positive and finite",
            )),
        }
    }
}

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PartialPalette {
    pub(crate) name: Option<String>,
    pub(crate) mode: Option<Mode>,
    #[serde(default)]
    pub(crate) seeds: Vec<AuthoredSeed>,
    pub(crate) background: Option<QuantizedRgb>,
    pub(crate) foreground: Option<QuantizedRgb>,
    pub(crate) accent: Option<QuantizedRgb>,
    #[serde(default)]
    pub(crate) ansi: Vec<Option<QuantizedRgb>>,
    #[serde(default)]
    pub(crate) desktop: BTreeMap<String, QuantizedRgb>,
    pub(crate) editor: Option<EditorOverrides>,
}

impl PartialPalette {
    pub(crate) fn has_weighted_seeds(&self) -> bool {
        self.seeds.iter().any(|s| s.weight.is_some())
    }

    pub(crate) fn resolve(&self, name: &str, limits: PaletteLimits) -> Result<Palette, String> {
        if self.seeds.is_empty() {
            return Err("expected at least one seed".into());
        }
        if self.ansi.len() > 16 {
            return Err("ansi accepts at most 16 slots".into());
        }
        validate_desktop_roles(&self.desktop)?;
        let mut palette = wallpaper::from_authored_seeds(self, limits);
        palette.name = self.name.as_deref().unwrap_or(name).to_owned();
        Ok(palette)
    }
}

impl Config {
    pub fn scheme_names(&self) -> BTreeSet<&str> {
        BUILTINS
            .iter()
            .map(|(name, _)| *name)
            .chain(self.palettes.keys().map(String::as_str))
            .collect()
    }

    pub fn resolve_scheme(&self, name: &str) -> io::Result<Palette> {
        let builtin;
        let preset = if let Some(custom) = self.palettes.get(name) {
            custom
        } else {
            let (_, json) = BUILTINS.iter().find(|(id, _)| *id == name).ok_or_else(|| {
                io::Error::new(
                    io::ErrorKind::NotFound,
                    format!("unknown palette {name:?}. Run 'tyrian schemes' to list names"),
                )
            })?;
            builtin = serde_json::from_str::<PartialPalette>(json)?;
            &builtin
        };
        preset
            .resolve(name, self.palette_limits)
            .map_err(|message| {
                io::Error::new(
                    io::ErrorKind::InvalidData,
                    format!("palette {name:?}: {message}"),
                )
            })
    }
}

pub fn default_palette() -> Result<Palette, serde_json::Error> {
    serde_json::from_str::<PartialPalette>(GRUVBOX)?
        .resolve("gruvbox", PaletteLimits::default())
        .map_err(serde::de::Error::custom)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::{Value, json};

    fn resolve(preset: Value) -> Palette {
        serde_json::from_value::<PartialPalette>(preset)
            .unwrap()
            .resolve("test", PaletteLimits::default())
            .unwrap()
    }

    #[test]
    fn weights_are_relative_and_break_ties_in_declaration_order() {
        let make = |weights: [f64; 3]| {
            json!({"seeds": [
            {"color":"#ca9ee6", "weight":weights[0]}, {"color":"#8caaee", "weight":weights[1]},
            {"color":"#e5c890", "weight":weights[2]}]})
        };
        let equal = resolve(json!({"seeds":["#ca9ee6", "#8caaee", "#e5c890"]}));
        let weighted = resolve(make([0.5, 0.5, 0.5]));
        assert_eq!(
            serde_json::to_value(equal).unwrap(),
            serde_json::to_value(weighted).unwrap()
        );
        let a = resolve(make([3.0, 2.0, 1.0]));
        let scaled = resolve(make([1.5, 1.0, 0.5]));
        assert_eq!(
            serde_json::to_value(&a).unwrap(),
            serde_json::to_value(scaled).unwrap()
        );
        let swapped = resolve(make([3.0, 1.0, 2.0]));
        assert_eq!(a.desktop["primary"], swapped.desktop["primary"]);
        assert_eq!(a.desktop["secondary"], swapped.desktop["secondary"]);
        let new_dominant = resolve(make([1.0, 4.0, 2.0]));
        assert_eq!(new_dominant.seeds[0], a.seeds[1]);
        assert_eq!(new_dominant.desktop["primary"], new_dominant.accent);
        for invalid in [json!(0), json!(-1), json!("high")] {
            assert!(
                serde_json::from_value::<PartialPalette>(
                    json!({"seeds":[{"color":"#abcdef", "weight":invalid}]})
                )
                .is_err()
            );
        }
    }

    #[test]
    fn surface_anchors_are_independent_and_desktop_overrides_win() {
        for (mode, bg, fg) in [
            ("dark", "#303446", "#c6d0f5"),
            ("light", "#eff1f5", "#4c4f69"),
        ] {
            let seed_only = json!({"seeds":["#ca9ee6"], "mode":mode});
            let generated = resolve(seed_only.clone());
            let mut input = seed_only.clone();
            input["background"] = bg.into();
            let bg_only = resolve(input);
            assert_eq!(String::from(bg_only.desktop["surface"]), bg);
            assert_eq!(bg_only.desktop["onSurface"], generated.desktop["onSurface"]);
            let mut input = seed_only;
            input["foreground"] = fg.into();
            let fg_only = resolve(input.clone());
            assert_eq!(String::from(fg_only.desktop["onSurface"]), fg);
            assert_eq!(fg_only.desktop["surface"], generated.desktop["surface"]);
            input["background"] = bg.into();
            input["desktop"] = json!({"surface":"#102030","onSurfaceVariant":"#778899"});
            let custom = resolve(input);
            assert_eq!(String::from(custom.desktop["surface"]), "#102030");
            assert_eq!(String::from(custom.desktop["onSurfaceVariant"]), "#778899");
        }
    }

    #[test]
    fn seed_shares_tint_panels_even_with_the_same_dominant_seed_and_text() {
        let make = |warm, cool| {
            resolve(json!({
                "background": "#282828", "foreground": "#dddddd", "accent": "#83a598",
                "seeds": [
                    {"color":"#777777","weight":5},
                    {"color":"#cc7733","weight":warm},
                    {"color":"#4488dd","weight":cool}
                ]
            }))
        };
        let warm = make(4, 1);
        let cool = make(1, 4);
        for role in ["surfaceContainerHighest", "primaryContainer"] {
            let a = bevy_color::Oklaba::from(warm.desktop[role]);
            let b = bevy_color::Oklaba::from(cool.desktop[role]);
            assert!(a.b > b.b, "{role} should get warmer");
        }
        for role in ["primary", "surface", "onSurface"] {
            assert_eq!(warm.desktop[role], cool.desktop[role]);
        }
    }

    #[test]
    fn supporting_accents_share_a_primary_and_keep_chart_strokes_distinct() {
        use bevy_color::{Oklaba, Oklcha};

        for (mode, bg, primary) in [
            ("dark", "#282828", "#83a598"),
            ("light", "#eff1f5", "#406650"),
        ] {
            let make = |warm, cool| {
                resolve(json!({
                    "mode":mode, "background":bg, "accent":primary,
                    "seeds":[{"color":"#e07030","weight":warm},{"color":"#8970cc","weight":cool}]
                }))
            };
            let a = make(4, 1);
            let b = make(1, 4);
            assert_eq!(String::from(a.desktop["primary"]), primary);
            assert_eq!(a.desktop["secondary"], b.desktop["secondary"]);
            assert_ne!(a.desktop["tertiary"], b.desktop["tertiary"]);
            assert!(Oklcha::from(a.desktop["secondary"]).chroma < Oklcha::from(a.accent).chroma);
            for role in ["secondary", "tertiary"] {
                for surface in ["surface", "surfaceContainer", "surfaceContainerHighest"] {
                    assert!(
                        a.desktop[role].contrast(a.desktop[surface]) >= 3.0,
                        "{mode}: {role}/{surface}"
                    );
                }
            }
            let secondary = Oklaba::from(a.desktop["secondary"]);
            let tertiary = Oklaba::from(a.desktop["tertiary"]);
            assert!((secondary.lightness - tertiary.lightness).abs() > 0.06);
        }

        let gray = resolve(json!({"accent":"#aaaaaa", "seeds":["#888888"]}));
        for role in ["secondary", "tertiary"] {
            assert!(Oklcha::from(gray.desktop[role]).chroma < 0.012);
        }
        assert_ne!(gray.desktop["secondary"], gray.desktop["tertiary"]);
    }

    #[test]
    fn builtin_files_and_named_selections_produce_the_same_snapshot() {
        for (name, json) in BUILTINS {
            let selected = Config::default().resolve_scheme(name).unwrap();
            let imported: Palette = serde_json::from_str(json).unwrap();
            let snapshot = serde_json::to_value(&selected).unwrap();
            assert_eq!(serde_json::to_value(imported).unwrap(), snapshot);
            let restored: Palette = serde_json::from_value(snapshot.clone()).unwrap();
            assert_eq!(serde_json::to_value(restored).unwrap(), snapshot);
            for (label, surface) in [
                ("onSurfaceVariant", "surfaceContainerHighest"),
                ("inverseOnSurface", "inverseSurface"),
                ("onPrimary", "primary"),
            ] {
                assert!(
                    selected.desktop[label].contrast(selected.desktop[surface]) >= 4.5,
                    "{name}: {label}"
                );
            }
            assert_eq!(selected.desktop["green"], selected.ansi[2]);
        }
    }
}
