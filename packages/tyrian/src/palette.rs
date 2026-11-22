use crate::color::Rgb;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

#[derive(Clone, Copy, Deserialize, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Mode {
    Dark,
    Light,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub struct Palette {
    pub name: String,
    pub mode: Mode,
    pub background: Rgb,
    pub foreground: Rgb,
    pub accent: Rgb,
    pub ansi: [Rgb; 16],
}

impl Palette {
    pub fn wallpaper(seed: Rgb, mode: Mode) -> Self {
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
        let Self {
            background: bg,
            foreground: fg,
            accent,
            ansi,
            ..
        } = *self;
        let mut colors = BTreeMap::new();
        for (index, &color) in ansi.iter().enumerate() {
            colors.insert(format!("term{index}"), color);
        }
        let mut roles = |color, names: &str| {
            for name in names.split_ascii_whitespace() {
                colors.insert(name.to_owned(), color);
            }
        };
        let surface = |fraction| bg.mix(fg, fraction);
        roles(bg, "background surface surfaceDim base shadow scrim");
        roles(fg, "onBackground onSurface text inverseSurface");
        roles(surface(0.78), "onSurfaceVariant subtext1");
        roles(surface(0.57), "outline subtext0 overlay2");
        roles(surface(0.38), "outlineVariant overlay1");
        roles(surface(0.24), "overlay0");
        roles(surface(0.03), "surfaceContainerLowest crust");
        roles(surface(0.06), "surfaceContainerLow mantle");
        roles(surface(0.09), "surfaceContainer surface0");
        roles(surface(0.13), "surfaceContainerHigh surface1");
        roles(
            surface(0.18),
            "surfaceContainerHighest surface2 surfaceVariant",
        );
        roles(surface(0.23), "surfaceBright");
        roles(bg, "inverseOnSurface");
        roles(
            surface(0.50),
            "neutral_paletteKeyColor neutral_variant_paletteKeyColor",
        );
        for (role, color) in [
            ("primary", accent),
            ("secondary", ansi[6]),
            ("tertiary", ansi[5]),
            ("error", ansi[1]),
            ("success", ansi[2]),
        ] {
            let on = if color.contrast(Rgb::BLACK) >= color.contrast(Rgb::WHITE) {
                Rgb::BLACK
            } else {
                Rgb::WHITE
            };
            let title = format!("{}{}", role[..1].to_ascii_uppercase(), &role[1..]);
            let container = bg.mix(color, 0.26);
            for (key, value) in [
                (role.into(), color),
                (format!("on{title}"), on),
                (format!("{role}Container"), container),
                (format!("on{title}Container"), fg),
                (format!("{role}_paletteKeyColor"), color),
                (format!("{role}Fixed"), color),
                (format!("{role}FixedDim"), color.mix(bg, 0.10)),
                (format!("on{title}Fixed"), on),
                (format!("on{title}FixedVariant"), on),
            ] {
                colors.insert(key, value);
            }
        }
        for (color, names) in [
            (accent, "surfaceTint inversePrimary"),
            (ansi[1], "red maroon knegative knegativeSelection"),
            (ansi[2], "green kpositive kpositiveSelection"),
            (ansi[3], "yellow peach kneutral kneutralSelection"),
            (ansi[4], "blue sapphire klink klinkSelection"),
            (ansi[5], "mauve pink lavender kvisited kvisitedSelection"),
            (ansi[6], "teal sky"),
            (ansi[9], "rosewater flamingo"),
        ] {
            for name in names.split_ascii_whitespace() {
                colors.insert(name.into(), color);
            }
        }
        let colors: BTreeMap<_, _> = colors
            .into_iter()
            .map(|(name, rgb)| (name, String::from(rgb)[1..].to_owned()))
            .collect();
        serde_json::json!({
            "name": self.name,
            "mode": self.mode,
            "flavour": "default",
            "variant": "default",
            "colours": colors,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wallpaper_keeps_text_readable_and_default_ansi_families_distinct() {
        for seed in [Rgb(128, 128, 128), Rgb(24, 90, 220), Rgb(245, 80, 10)] {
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
    fn caelestia_named_colors_share_the_ansi_values() {
        let palette: Palette = serde_json::from_str(include_str!("../gruvbox.json")).unwrap();
        let export = palette.caelestia();
        assert_eq!(export["colours"]["red"], "fb4934");
        assert_eq!(export["colours"]["red"], export["colours"]["term1"]);
        assert_eq!(export["colours"]["surface"], "282828");
    }
}
