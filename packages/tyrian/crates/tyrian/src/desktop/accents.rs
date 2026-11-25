//! Supporting colors for controls and charts in an authored desktop palette.
use super::{Roles, hct, rgb};
use crate::{QuantizedRgb, config::PartialPalette};
use material_color_utilities::hct::Hct;

fn swatch(hue: f64, chroma: f64, tone: f64) -> QuantizedRgb {
    rgb(Hct::from(hue, chroma, tone.clamp(0.0, 100.0)).to_int())
}

pub(super) fn apply_supporting(
    roles: &mut Roles,
    primary: QuantizedRgb,
    ranked: &[(QuantizedRgb, f64)],
    preset: &PartialPalette,
) {
    let main = hct(primary);
    // Keep the secondary in the primary hue family. Reserve a single contrasting
    // hue for tertiary, preferably one already present in the weighted palette.
    let secondary_chroma = (main.chroma() * 0.48).min(18.0);
    let contrast_seed = ranked.iter().map(|&(c, _)| hct(c)).find(|s| {
        let distance = ((s.hue() - main.hue() + 180.0).rem_euclid(360.0) - 180.0).abs();
        s.chroma() >= 10.0 && (main.chroma() < 8.0 || distance >= 45.0)
    });
    let (tertiary_hue, tertiary_chroma) = match contrast_seed {
        Some(seed) => (seed.hue(), (seed.chroma() * 0.48).min(23.0)),
        None => (main.hue() + 60.0, (main.chroma() * 0.65).min(23.0)),
    };

    let panel = |role: &str| preset.desktop.get(role).copied().unwrap_or(roles[role]);
    let surfaces = [
        panel("surface"),
        panel("surfaceContainer"),
        panel("surfaceContainerHigh"),
        panel("surfaceContainerHighest"),
    ];
    let dark = hct(surfaces[0]).tone() < 50.0;
    let direction = if dark { 1.0 } else { -1.0 };
    let end = if dark {
        QuantizedRgb::WHITE
    } else {
        QuantizedRgb::BLACK
    };
    let readable_mark = |mark: QuantizedRgb| {
        let closest = surfaces
            .iter()
            .copied()
            .min_by(|a, b| mark.contrast(*a).total_cmp(&mark.contrast(*b)))
            .unwrap();
        mark.readable_on(closest, end, 3.0)
    };
    let secondary_tone = if dark {
        (main.tone() - 9.0).clamp(45.0, 78.0)
    } else {
        (main.tone() + 9.0).clamp(22.0, 55.0)
    };
    let secondary = readable_mark(swatch(main.hue(), secondary_chroma, secondary_tone));
    // Separate the chart strokes in lightness as well as hue, including grayscale schemes.
    let secondary = preset
        .desktop
        .get("secondary")
        .copied()
        .unwrap_or(secondary);
    let tertiary = readable_mark(swatch(
        tertiary_hue,
        tertiary_chroma,
        hct(secondary).tone() + direction * 11.0,
    ));

    // Use Material's secondary tone ladder for both supporting families. Its
    // tertiary container can otherwise become the brightest fill on a dark panel.
    let material_tone = hct(roles["secondary"]).tone();
    let mut updates = Roles::new();
    for (role, &reference) in roles
        .iter()
        .filter(|(k, _)| k.to_ascii_lowercase().contains("secondary"))
    {
        let partner = role
            .replace("secondary", "tertiary")
            .replace("Secondary", "Tertiary");
        let tone = hct(reference).tone();
        let (secondary_color, tertiary_color) = match role.as_str() {
            "secondary" => (secondary, tertiary),
            "secondaryDim" => {
                let offset = tone - material_tone;
                (
                    swatch(main.hue(), secondary_chroma, hct(secondary).tone() + offset),
                    swatch(tertiary_hue, tertiary_chroma, hct(tertiary).tone() + offset),
                )
            }
            _ => (
                swatch(main.hue(), secondary_chroma, tone),
                swatch(tertiary_hue, tertiary_chroma, tone),
            ),
        };
        updates.insert(role.clone(), secondary_color);
        updates.insert(partner, tertiary_color);
    }
    roles.extend(updates);
}
