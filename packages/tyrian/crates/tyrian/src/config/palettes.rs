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

#[derive(Debug, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct PartialPalette {
    pub(crate) name: Option<String>,
    pub(crate) mode: Option<Mode>,
    #[serde(default)]
    pub(crate) seeds: Vec<QuantizedRgb>,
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
    fn resolve(&self, name: &str, limits: PaletteLimits) -> Result<Palette, String> {
        let (&first, rest) = self
            .seeds
            .split_first()
            .ok_or("expected at least one seed")?;
        if self.ansi.len() > 16 {
            return Err("ansi accepts at most 16 slots".into());
        }
        validate_desktop_roles(&self.desktop)?;
        let mut palette = wallpaper::from_authored_seeds(first, rest, self, limits);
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
