//! Map authored colors to Material role families before expanding Caelestia's aliases.
use super::{
    Roles, accents, fill_material, finish, hct, import_key_aliases, rgb, surfaces::SurfaceRamp,
};
use crate::{Mode, QuantizedRgb, config::PartialPalette};
use material_color_utilities::hct::Hct;

// Transfer Material's role tone to an authored hue and chroma.
fn at_tone(color: QuantizedRgb, tone: f64) -> QuantizedRgb {
    let source = hct(color);
    rgb(Hct::from(source.hue(), source.chroma(), tone.clamp(0.0, 100.0)).to_int())
}

fn ink_on(fill: QuantizedRgb, ink: QuantizedRgb) -> QuantizedRgb {
    let end = if fill.contrast(QuantizedRgb::BLACK) >= fill.contrast(QuantizedRgb::WHITE) {
        QuantizedRgb::BLACK
    } else {
        QuantizedRgb::WHITE
    };
    ink.readable_on(fill, end, 4.5)
}

pub(crate) fn authored(
    preset: &PartialPalette,
    ranked: &[(QuantizedRgb, f64)],
    mode: Mode,
    accent: QuantizedRgb,
) -> Roles {
    let mut roles = Roles::new();
    fill_material(&mut roles, ranked[0].0, mode);
    let primary = preset.desktop.get("primary").copied().unwrap_or(accent);
    let ansi = |index: usize| preset.ansi.get(index).copied().flatten();
    let ramp = SurfaceRamp::new(&roles, preset, ranked);

    for (role, value) in &mut roles {
        let tone = hct(*value).tone();
        let lower = role.to_ascii_lowercase();
        let color = match role.as_str() {
            "surface" | "background" => preset.background,
            "onSurface" | "onBackground" => preset.foreground,
            "surfaceDim"
            | "surfaceBright"
            | "surfaceVariant"
            | "inverseOnSurface"
            | "surfaceContainer"
            | "surfaceContainerLowest"
            | "surfaceContainerLow"
            | "surfaceContainerHigh"
            | "surfaceContainerHighest"
            | "outlineVariant"
            | "onSurfaceVariant"
            | "outline"
            | "inverseSurface"
            | "neutralPaletteKeyColor"
            | "neutralVariantPaletteKeyColor"
            | "surfaceTint"
            | "primaryContainer"
            | "onPrimaryContainer" => Some(ramp.shade(*value)),
            "primary" => Some(primary),
            _ if lower.contains("primary") => Some(at_tone(primary, tone)),
            "error" => ansi(1),
            _ if lower.contains("error") => ansi(1).map(|c| at_tone(c, tone)),
            _ => None,
        };
        if let Some(color) = color {
            *value = color;
        }
    }
    accents::apply_supporting(&mut roles, primary, ranked, preset);
    for (slot, names) in [
        (1, &["red", "knegative"][..]),
        (2, &["green", "success", "kpositive"]),
        (3, &["yellow", "kneutral"]),
        (4, &["blue", "klink"]),
        (5, &["pink", "kvisited"]),
        (6, &["teal"]),
    ] {
        if let Some(color) = ansi(slot) {
            for &name in names {
                roles.insert(name.into(), color);
            }
        }
    }

    // A custom fill can have any tone. Keep generated label colors readable on it.
    let mut overrides = preset.desktop.clone();
    import_key_aliases(&mut overrides);
    roles.extend(overrides.iter().map(|(name, &color)| (name.clone(), color)));
    for (fill, label) in [
        ("primary", "onPrimary"),
        ("primaryContainer", "onPrimaryContainer"),
        ("secondary", "onSecondary"),
        ("tertiary", "onTertiary"),
        ("secondaryContainer", "onSecondaryContainer"),
        ("tertiaryContainer", "onTertiaryContainer"),
        ("inverseSurface", "inverseOnSurface"),
        ("error", "onError"),
        ("success", "onSuccess"),
    ] {
        if let Some(&color) = roles.get(fill)
            && !overrides.contains_key(label)
        {
            let ink = roles.get(label).copied().unwrap_or(roles["onSurface"]);
            roles.insert(label.into(), ink_on(color, ink));
        }
    }
    if !overrides.contains_key("onSurfaceVariant") {
        let ink = roles["onSurfaceVariant"];
        // The same muted text appears on panels and on the main canvas.
        let closest = [
            "surface",
            "surfaceVariant",
            "surfaceContainerLowest",
            "surfaceContainerHighest",
            "surfaceBright",
            "surfaceDim",
        ]
        .map(|key| roles[key])
        .into_iter()
        .min_by(|a, b| a.contrast(ink).total_cmp(&b.contrast(ink)))
        .unwrap();
        roles.insert("onSurfaceVariant".into(), ink_on(closest, ink));
    }
    finish(roles, mode)
}
