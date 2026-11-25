//! User configuration and the default limits for palette generation.

mod palettes;

use crate::palette::Palette;
use crate::paths::{config_dir, optional};
pub use palettes::{PartialPalette, default_palette};
use serde::{Deserialize, Serialize};
use std::{collections::BTreeMap, fs::File, io};

/// The contents of `$XDG_CONFIG_HOME/tyrian/config.json`.
#[derive(Debug, Default, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Config {
    /// Follow Caelestia wallpaper changes until a runtime selection overrides this setting.
    /// Defaults to false.
    pub follow_wallpaper: bool,
    /// Maximum shifts used when generating a palette from a wallpaper or seed.
    pub palette_limits: PaletteLimits,
    /// Named presets. A configured entry takes precedence over the built-in of the same name.
    pub palettes: BTreeMap<String, PartialPalette>,
    /// Use this named scheme until a palette is explicitly selected.
    pub default_scheme: Option<String>,
    /// Application configuration fragments rendered from the active palette.
    pub targets: BTreeMap<String, Target>,
}

#[derive(Debug, Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct Target {
    pub path: std::path::PathBuf,
    pub text: String,
    /// Executable and literal arguments to run after installing the fragment.
    pub on_change: Option<Vec<String>>,
}

#[derive(Clone, Copy, Debug, Deserialize, PartialEq)]
#[serde(
    untagged,
    expecting = "an absolute chroma distance or a percentage such as \"64%\""
)]
pub(crate) enum ChromaLimit {
    Absolute(f64),
    Percent(#[serde(deserialize_with = "deserialize_percent")] f64),
}

/// Maximum OKLCH distances from an anchor for a single role.
#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
pub struct AnchorLimits {
    pub(crate) hue: f64,
    pub(crate) chroma: ChromaLimit,
    pub(crate) lightness: f64,
}

/// Independent generation limits for ANSI colors and the two text surfaces.
#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Serialize)]
#[serde(try_from = "PaletteLimitOverrides")]
pub struct PaletteLimits {
    pub ansi: AnchorLimits,
    pub background: AnchorLimits,
    pub foreground: AnchorLimits,
}

impl Default for PaletteLimits {
    fn default() -> Self {
        Self {
            ansi: AnchorLimits {
                hue: 15.0,
                chroma: ChromaLimit::Percent(64.0),
                lightness: 0.46,
            },
            background: AnchorLimits {
                hue: 180.0,
                chroma: ChromaLimit::Absolute(0.02),
                lightness: 0.015,
            },
            foreground: AnchorLimits {
                hue: 65.0,
                chroma: ChromaLimit::Absolute(0.03),
                lightness: 0.04,
            },
        }
    }
}

impl Default for AnchorLimits {
    fn default() -> Self {
        PaletteLimits::default().ansi
    }
}

// A partial role inherits each omitted coordinate from that role's own defaults.
#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
struct AnchorLimitOverrides {
    hue: Option<f64>,
    chroma: Option<ChromaLimit>,
    lightness: Option<f64>,
}

impl AnchorLimitOverrides {
    fn resolve(self, defaults: AnchorLimits) -> Result<AnchorLimits, &'static str> {
        AnchorLimits::validated(
            self.hue.unwrap_or(defaults.hue),
            self.chroma.unwrap_or(defaults.chroma),
            self.lightness.unwrap_or(defaults.lightness),
        )
    }
}

#[derive(Default, Deserialize)]
#[serde(default, deny_unknown_fields)]
struct PaletteLimitOverrides {
    ansi: AnchorLimitOverrides,
    background: AnchorLimitOverrides,
    foreground: AnchorLimitOverrides,
}

impl TryFrom<PaletteLimitOverrides> for PaletteLimits {
    type Error = String;

    fn try_from(overrides: PaletteLimitOverrides) -> Result<Self, Self::Error> {
        let defaults = Self::default();
        Ok(Self {
            ansi: overrides
                .ansi
                .resolve(defaults.ansi)
                .map_err(|e| format!("paletteLimits.ansi.{e}"))?,
            background: overrides
                .background
                .resolve(defaults.background)
                .map_err(|e| format!("paletteLimits.background.{e}"))?,
            foreground: overrides
                .foreground
                .resolve(defaults.foreground)
                .map_err(|e| format!("paletteLimits.foreground.{e}"))?,
        })
    }
}

fn deserialize_percent<'de, D: serde::Deserializer<'de>>(deserializer: D) -> Result<f64, D::Error> {
    let value = String::deserialize(deserializer)?;
    value
        .strip_suffix('%')
        .and_then(|number| number.parse().ok())
        .ok_or_else(|| serde::de::Error::custom("expected a chroma percentage such as 64%"))
}

impl Config {
    pub fn load() -> io::Result<Self> {
        if let Some(dir) = config_dir()
            && let Some(file) = optional(File::open(dir.join("config.json")))?
        {
            return Ok(serde_json::from_reader(file)?);
        }
        Ok(Self::default())
    }
}

pub fn configured_default() -> io::Result<Palette> {
    let settings = Config::load()?;
    settings.resolve_scheme(settings.default_scheme.as_deref().unwrap_or("gruvbox"))
}

impl ChromaLimit {
    pub(crate) fn at(self, anchor_chroma: f64) -> f64 {
        match self {
            Self::Absolute(delta) => delta,
            Self::Percent(percent) => anchor_chroma * percent / 100.0,
        }
    }
}

impl Serialize for ChromaLimit {
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        match self {
            Self::Absolute(value) => serializer.serialize_f64(*value),
            Self::Percent(value) => serializer.collect_str(&format_args!("{value}%")),
        }
    }
}

impl AnchorLimits {
    pub fn new(hue: f64, chroma: f64, lightness: f64) -> Option<Self> {
        Self::validated(hue, ChromaLimit::Absolute(chroma), lightness).ok()
    }

    fn validated(hue: f64, chroma: ChromaLimit, lightness: f64) -> Result<Self, &'static str> {
        if !(0.0..=180.0).contains(&hue) {
            return Err("hue must be between 0 and 180 degrees");
        }
        match chroma {
            ChromaLimit::Absolute(value) if !(0.0..=0.4).contains(&value) => {
                return Err("chroma must be between 0 and 0.4");
            }
            ChromaLimit::Percent(value) if !(0.0..=100.0).contains(&value) => {
                return Err("chroma must be between 0% and 100%");
            }
            _ => {}
        }
        if !(0.0..=1.0).contains(&lightness) {
            return Err("lightness must be between 0 and 1");
        }
        Ok(Self {
            hue,
            chroma,
            lightness,
        })
    }

    pub fn from_percent(hue: u16, chroma: u16, lightness: u16) -> Option<Self> {
        // The original Studio influence sliders used percentages of these absolute limits.
        if [hue, chroma, lightness].into_iter().any(|v| v > 200) {
            return None;
        }
        Self::new(
            15.0 * f64::from(hue) / 100.0,
            0.12 * f64::from(chroma) / 100.0,
            0.45 * f64::from(lightness) / 100.0,
        )
    }
}

impl std::str::FromStr for AnchorLimits {
    type Err = &'static str;

    fn from_str(value: &str) -> Result<Self, Self::Err> {
        let error = "expected hue,chroma,lightness with hue 0..180, chroma 0..0.4 or 0%..100%, and lightness 0..1";
        let mut parts = value.split(',');
        let hue = parts.next().and_then(|s| s.parse().ok()).ok_or(error)?;
        let chroma = parts.next().ok_or(error)?;
        let chroma = match chroma.strip_suffix('%') {
            Some(percent) => ChromaLimit::Percent(percent.parse().map_err(|_| error)?),
            None => ChromaLimit::Absolute(chroma.parse().map_err(|_| error)?),
        };
        let lightness = parts.next().and_then(|s| s.parse().ok()).ok_or(error)?;
        if parts.next().is_some() {
            return Err(error);
        }
        Self::validated(hue, chroma, lightness)
    }
}

impl PaletteLimits {
    pub fn role_mut(&mut self, role: &str) -> Option<&mut AnchorLimits> {
        match role {
            "ansi" => Some(&mut self.ansi),
            "background" => Some(&mut self.background),
            "foreground" => Some(&mut self.foreground),
            _ => None,
        }
    }
}

impl From<AnchorLimits> for PaletteLimits {
    fn from(ansi: AnchorLimits) -> Self {
        Self {
            ansi,
            ..Self::default()
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn omitted_follow_wallpaper_uses_the_config_default() {
        let empty: Config = serde_json::from_str("{}").unwrap();
        assert!(!Config::default().follow_wallpaper);
        assert_eq!(empty.follow_wallpaper, Config::default().follow_wallpaper);
        let enabled: Config = serde_json::from_str(r#"{"followWallpaper":true}"#).unwrap();
        assert!(enabled.follow_wallpaper);
    }

    #[test]
    fn partial_config_inherits_each_roles_limits() {
        let config: Config = serde_json::from_str(
            r#"{"paletteLimits":{"ansi":{"chroma":"51.5%"},"background":{"hue":0}}}"#,
        )
        .unwrap();
        let defaults = PaletteLimits::default();
        assert_eq!(
            config.palette_limits.ansi,
            AnchorLimits {
                chroma: ChromaLimit::Percent(51.5),
                ..defaults.ansi
            }
        );
        assert_eq!(
            config.palette_limits.background,
            AnchorLimits {
                hue: 0.0,
                ..defaults.background
            }
        );
        assert_eq!(config.palette_limits.foreground, defaults.foreground);
        let encoded = serde_json::to_value(config.palette_limits).unwrap();
        assert_eq!(
            serde_json::from_value::<PaletteLimits>(encoded).unwrap(),
            config.palette_limits
        );
    }

    #[test]
    fn invalid_configured_limits_are_rejected() {
        for limits in [
            r#"{"ansi":{"chroma":"105%"}}"#,
            r#"{"foreground":{"chroma":0.5}}"#,
            r#"{"ansi":{"chroma":"0.12"}}"#,
            r#"{"background":{"hue":181}}"#,
            r#"{"ansi":{"lightness":-0.1}}"#,
            r#"{"ansi":{"saturation":0.2}}"#,
            r#"{"accent":{}}"#,
        ] {
            assert!(
                serde_json::from_str::<PaletteLimits>(limits).is_err(),
                "{limits}"
            );
        }
    }

    #[test]
    fn ansi_limits_accept_relative_and_absolute_chroma() {
        let explicit: AnchorLimits = "15,64%,0.46".parse().unwrap();
        assert_eq!(explicit.chroma, AnchorLimits::default().chroma);
        let legacy = AnchorLimits::from_percent(100, 100, 100).unwrap();
        assert_eq!(legacy.chroma, ChromaLimit::Absolute(0.12));
        assert_eq!((legacy.hue, legacy.lightness), (15.0, 0.45));
        assert!(AnchorLimits::new(12.0, f64::NAN, 0.3).is_none());
        assert!(AnchorLimits::from_percent(201, 100, 100).is_none());
    }
}
