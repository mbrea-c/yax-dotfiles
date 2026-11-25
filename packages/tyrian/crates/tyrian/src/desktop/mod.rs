mod accents;
mod authored;
mod surfaces;

pub(crate) use authored::authored;

use crate::{Mode, QuantizedRgb};
use material_color_utilities::{
    dynamiccolor::{DynamicSchemeBuilder, MaterialDynamicColors, SpecVersion, Variant},
    hct::{Cam16, Hct},
    utils::color::{argb_from_rgb, blue_from_argb, green_from_argb, red_from_argb},
};
use std::cell::LazyCell;
use std::collections::BTreeMap;

pub(crate) type Roles = BTreeMap<String, QuantizedRgb>;

fn argb(QuantizedRgb(r, g, b): QuantizedRgb) -> u32 {
    argb_from_rgb(r, g, b)
}

fn hct(color: QuantizedRgb) -> Hct {
    Hct::from_int(argb(color))
}

fn rgb(value: u32) -> QuantizedRgb {
    QuantizedRgb(
        red_from_argb(value),
        green_from_argb(value),
        blue_from_argb(value),
    )
}

fn camel_case(name: &str) -> String {
    let mut words = name.split('_');
    let mut result = words.next().unwrap_or_default().to_owned();
    for word in words {
        let mut chars = word.chars();
        if let Some(first) = chars.next() {
            result.push(first.to_ascii_uppercase());
            result.push_str(chars.as_str());
        }
    }
    result
}

// Caelestia harmonizes its named desktop colors more strongly than Material's
// standard blend. The terminal palette follows its own hue constraints.
fn harmonize(from: u32, target: QuantizedRgb, tone_boost: f64) -> QuantizedRgb {
    let from = Hct::from_int(0xff000000 | from);
    let to = Hct::from_int(argb(target));
    let delta = (to.hue() - from.hue() + 180.0).rem_euclid(360.0) - 180.0;
    let hue = from.hue() + delta.signum() * (delta.abs() * 0.8).min(100.0);
    rgb(Hct::from(hue, from.chroma(), from.tone() * (1.0 + tone_boost)).to_int())
}

const KEY_ALIASES: [(&str, &str); 5] = [
    ("primaryPaletteKeyColor", "primary_paletteKeyColor"),
    ("secondaryPaletteKeyColor", "secondary_paletteKeyColor"),
    ("tertiaryPaletteKeyColor", "tertiary_paletteKeyColor"),
    ("neutralPaletteKeyColor", "neutral_paletteKeyColor"),
    (
        "neutralVariantPaletteKeyColor",
        "neutral_variant_paletteKeyColor",
    ),
];

fn import_key_aliases(roles: &mut Roles) {
    for (name, legacy) in KEY_ALIASES {
        if let Some(&value) = roles.get(legacy) {
            roles.entry(name.to_owned()).or_insert(value);
        }
    }
}

fn fill_material(roles: &mut Roles, seed: QuantizedRgb, mode: Mode) {
    let dark = matches!(mode, Mode::Dark);
    let scheme = LazyCell::new(|| {
        DynamicSchemeBuilder::default()
            .source_color_hct(Hct::from_int(argb(seed)))
            .variant(Variant::TonalSpot)
            .spec_version(SpecVersion::Spec2025)
            .is_dark(dark)
            .build()
    });

    for role in MaterialDynamicColors::new().all_dynamic_colors() {
        roles
            .entry(camel_case(role.name()))
            .or_insert_with(|| rgb(role.get_argb(&scheme)));
    }
}

/// Complete an imported role table, preserving every color supplied by its author.
pub(crate) fn complete(mut roles: Roles, seed: QuantizedRgb, mode: Mode) -> Roles {
    import_key_aliases(&mut roles);
    fill_material(&mut roles, seed, mode);
    finish(roles, mode)
}

fn finish(mut roles: Roles, mode: Mode) -> Roles {
    let dark = matches!(mode, Mode::Dark);
    for (name, alias) in KEY_ALIASES {
        let color = roles[name];
        roles.entry(alias.into()).or_insert(color);
    }

    let key = roles["primaryPaletteKeyColor"];
    for (name, dark_anchor, light_anchor) in [
        ("rosewater", 0xf5e0dc, 0xdc8a78),
        ("flamingo", 0xf2cdcd, 0xdd7878),
        ("pink", 0xf5c2e7, 0xea76cb),
        ("mauve", 0xcba6f7, 0x8839ef),
        ("red", 0xf38ba8, 0xd20f39),
        ("maroon", 0xeba0ac, 0xe64553),
        ("peach", 0xfab387, 0xfe640b),
        ("yellow", 0xf9e2af, 0xdf8e1d),
        ("green", 0xa6e3a1, 0x40a02b),
        ("teal", 0x94e2d5, 0x179299),
        ("sky", 0x89dceb, 0x04a5e5),
        ("sapphire", 0x74c7ec, 0x209fb5),
        ("blue", 0x89b4fa, 0x1e66f5),
        ("lavender", 0xb4befe, 0x7287fd),
    ] {
        roles.entry(name.into()).or_insert_with(|| {
            if dark {
                harmonize(dark_anchor, key, 0.05)
            } else {
                harmonize(light_anchor, key, -0.2)
            }
        });
    }
    let primary = roles["primary"];
    let selected = roles["onPrimaryFixedVariant"];
    for (name, anchor) in [
        ("klink", 0x2980b9),
        ("kvisited", 0x9b59b6),
        ("knegative", 0xda4453),
        ("kneutral", 0xf67400),
        ("kpositive", 0x27ae60),
    ] {
        roles
            .entry(name.into())
            .or_insert_with(|| harmonize(anchor, primary, 0.1));
        roles
            .entry(format!("{name}Selection"))
            .or_insert_with(|| harmonize(anchor, selected, 0.1));
    }
    for (name, dark_color, light_color) in [
        ("success", 0xb5ccba, 0x4f6354),
        ("onSuccess", 0x213528, 0xffffff),
        ("successContainer", 0x374b3e, 0xd1e8d5),
        ("onSuccessContainer", 0xd1e9d6, 0x0c1f13),
    ] {
        roles
            .entry(name.into())
            .or_insert(rgb(if dark { dark_color } else { light_color }));
    }
    for (name, source) in [
        ("base", "surface"),
        ("text", "onBackground"),
        ("subtext1", "onSurfaceVariant"),
        ("subtext0", "outline"),
    ] {
        let value = roles[source];
        roles.entry(name.into()).or_insert(value);
    }
    let surface = argb(roles["surface"]);
    let outline = argb(roles["outline"]);
    let endpoints = LazyCell::new(|| (Cam16::from_int(surface), Cam16::from_int(outline)));
    for (name, weight) in [
        ("overlay2", 0.86),
        ("overlay1", 0.71),
        ("overlay0", 0.57),
        ("surface2", 0.43),
        ("surface1", 0.29),
        ("surface0", 0.14),
    ] {
        roles.entry(name.into()).or_insert_with(|| {
            let (from, to) = &*endpoints;
            let mix = |a, b| a + (b - a) * weight;
            rgb(Cam16::from_ucs(
                mix(from.jstar(), to.jstar()),
                mix(from.astar(), to.astar()),
                mix(from.bstar(), to.bstar()),
            )
            .to_int())
        });
    }
    for (name, amount) in [("mantle", 0.03), ("crust", 0.05)] {
        roles.entry(name.into()).or_insert_with(|| {
            let hct = Hct::from_int(surface);
            let delta = hct.tone() * amount;
            rgb(Hct::from(hct.hue(), hct.chroma() - delta / 5.0, hct.tone() - delta).to_int())
        });
    }
    roles
}
