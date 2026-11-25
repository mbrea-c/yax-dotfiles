//! Map Material's neutral role spacing onto the palette's own colors.
use super::Roles;
use crate::{QuantizedRgb, config::PartialPalette};
use bevy_color::{Oklaba, Oklcha};

pub(super) struct SurfaceRamp {
    background: Oklaba,
    foreground: Oklaba,
    muted: Option<(f32, Oklaba)>,
    material_base: f32,
    material_span: f32,
    tint_a: f32,
    tint_b: f32,
}

impl SurfaceRamp {
    pub(super) fn new(
        roles: &Roles,
        preset: &PartialPalette,
        seeds: &[(QuantizedRgb, f64)],
    ) -> Self {
        let base = roles["surface"];
        let ink = roles["onSurface"];
        let mut tint_a = 0.0;
        let mut tint_b = 0.0;
        // A vivid accent may be frequent without making a good panel fill.
        // Bound each contribution before averaging so weight measures prominence.
        const MAX_TINT_CHROMA: f32 = 0.028;
        for &(color, share) in seeds {
            let lab = Oklaba::from(color);
            let chroma = lab.a.hypot(lab.b);
            let scale = share as f32 * MAX_TINT_CHROMA / chroma.max(MAX_TINT_CHROMA);
            tint_a += lab.a * scale;
            tint_b += lab.b * scale;
        }
        let material_base = Oklaba::from(base).lightness;
        let background = Oklaba::from(preset.background.unwrap_or(base));
        let foreground = Oklaba::from(preset.foreground.unwrap_or(ink));
        // Some authored palettes already carry a representative middle neutral as bright black.
        // Use it only inside the ramp; a vivid or inverse ANSI slot is unrelated to surfaces.
        let muted = preset.ansi.get(8).copied().flatten().and_then(|color| {
            let lab = Oklaba::from(color);
            let t = (lab.lightness - background.lightness)
                / (foreground.lightness - background.lightness);
            (t > 0.0 && t < 1.0 && lab.a.hypot(lab.b) <= 0.05).then_some((t, lab))
        });
        Self {
            background,
            foreground,
            muted,
            material_base,
            material_span: Oklaba::from(ink).lightness - material_base,
            tint_a,
            tint_b,
        }
    }

    pub(super) fn shade(&self, reference: QuantizedRgb) -> QuantizedRgb {
        // Material's own canvas and label are distinct in both light and dark mode.
        let t = (Oklaba::from(reference).lightness - self.material_base) / self.material_span;
        let position = t.clamp(0.0, 1.0);
        let (start, end, from, to) = match self.muted {
            Some((middle, muted)) if position < middle => (0.0, middle, self.background, muted),
            Some((middle, muted)) => (middle, 1.0, muted, self.foreground),
            None => (0.0, 1.0, self.background, self.foreground),
        };
        let mix = (position - start) / (end - start);
        // A smooth seed tint between each pair of anchors, zero at the anchors themselves.
        let tint = 4.0 * (position - start) * (end - position);
        let color = Oklaba::lab(
            (self.background.lightness
                + t * (self.foreground.lightness - self.background.lightness))
                .clamp(0.0, 1.0),
            from.a + mix * (to.a - from.a) + tint * self.tint_a,
            from.b + mix * (to.b - from.b) + tint * self.tint_b,
        );
        QuantizedRgb::from_oklch_gamut_mapped(Oklcha::from(color))
    }
}
