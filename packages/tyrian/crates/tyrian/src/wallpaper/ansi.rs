//! Adapt each reference shade towards a compatible wallpaper hue.

use super::{
    Seed,
    projection::{ANSI_CONTRAST, Projection, Shift, hue_delta, project},
    reference::{FAMILIES, Family},
};
use crate::{Mode, QuantizedRgb, config::AnchorLimits};
use bevy_color::{Oklaba, Oklcha, color_difference::EuclideanDistance};
use serde::Serialize;

const MAX_SEED_HUE_ERROR: f64 = 50.0;
const MIN_SEED_CHROMA: f32 = 0.025;
const FULL_CHROMA_SIGNAL: f32 = 0.10;
const FULL_COVERAGE_SIGNAL: f64 = 0.12;
const CHROMA_INFLUENCE: f32 = 0.24;
const LIGHTNESS_INFLUENCE: f32 = 0.10;
const ACCENT_CHROMA_BOOST: f32 = 0.016;
const MIN_ACCENT_SEPARATION: f32 = 0.065;

#[derive(Clone, Copy, Serialize)]
pub(super) struct SeedMatch {
    seed: usize,
    hue_error: f64,
    influence: f32,
}

#[derive(Serialize)]
pub(super) struct AnsiMatch {
    pub(super) family: &'static str,
    pub(super) anchor: QuantizedRgb,
    seed_match: Option<SeedMatch>,
    // The seed-adjusted shade before applying anchor limits or contrast.
    target: QuantizedRgb,
    #[serde(skip)]
    authored_normal: bool,
    pub(super) normal: QuantizedRgb,
    pub(super) bright: QuantizedRgb,
    normal_shift: Shift,
    bright_shift: Shift,
    pub(super) normal_contrast: f64,
    bright_contrast: f64,
}

fn match_seed(anchor: Oklcha, seeds: &[Seed], sampled_pixels: usize) -> Option<SeedMatch> {
    seeds
        .iter()
        .enumerate()
        .filter_map(|(index, seed)| {
            let lch = Oklcha::from(seed.lab);
            let hue_error = hue_delta(anchor.hue.into(), lch.hue.into()).abs();
            let hue_fit = 1.0 - (hue_error / MAX_SEED_HUE_ERROR).powi(2);
            let chroma = ((lch.chroma - MIN_SEED_CHROMA) / (FULL_CHROMA_SIGNAL - MIN_SEED_CHROMA))
                .clamp(0.0, 1.0);
            let coverage = (seed.coverage(sampled_pixels) / FULL_COVERAGE_SIGNAL)
                .sqrt()
                .min(1.0);
            let influence = (hue_fit.max(0.0) * coverage) as f32 * chroma;
            (influence > 0.0).then_some(SeedMatch {
                seed: index,
                hue_error,
                influence,
            })
        })
        .max_by(|a, b| {
            a.influence
                .total_cmp(&b.influence)
                .then_with(|| b.seed.cmp(&a.seed))
        })
}

fn adapted_target(anchor: Oklcha, seed: Oklcha, influence: f32) -> QuantizedRgb {
    let hue = hue_delta(anchor.hue.into(), seed.hue.into()) as f32;
    // Hue supplies the image's character. Preserve most of the reference tone and chroma.
    QuantizedRgb::from_oklch_gamut_mapped(Oklcha::lch(
        anchor.lightness + (seed.lightness - anchor.lightness) * influence * LIGHTNESS_INFLUENCE,
        anchor.chroma + (seed.chroma - anchor.chroma) * influence * CHROMA_INFLUENCE,
        (anchor.hue + hue * influence).rem_euclid(360.0),
    ))
}

impl AnsiMatch {
    fn build(
        family: Family,
        seeds: &[Seed],
        sampled_pixels: usize,
        mode: Mode,
        background: QuantizedRgb,
        limits: AnchorLimits,
        supplied: Option<QuantizedRgb>,
    ) -> Self {
        let anchor = family.anchor(mode);
        let lch = Oklcha::from(anchor);
        let seed_match = match_seed(lch, seeds, sampled_pixels);
        let target = seed_match.map_or(anchor, |matched| {
            adapted_target(lch, seeds[matched.seed].lab.into(), matched.influence)
        });
        let normal = supplied
            .unwrap_or_else(|| project(anchor, target, limits, background, Projection::Ansi));
        let mut result = Self {
            family: family.name,
            anchor,
            seed_match,
            target,
            authored_normal: supplied.is_some(),
            normal,
            bright: normal,
            normal_shift: Shift::between(lch, normal.into()),
            bright_shift: Shift::between(lch, normal.into()),
            normal_contrast: normal.contrast(background),
            bright_contrast: normal.contrast(background),
        };
        result.update_bright(background, limits);
        result
    }

    fn update_bright(&mut self, background: QuantizedRgb, limits: AnchorLimits) {
        self.bright = project(
            self.anchor,
            self.normal,
            limits,
            background,
            Projection::Bright {
                normal: self.normal,
                contrast: (self.normal_contrast + 1.5).max(7.0),
            },
        );
        self.bright_shift = Shift::between(self.anchor.into(), self.bright.into());
        self.bright_contrast = self.bright.contrast(background);
    }
}

pub(super) fn build(
    seeds: &[Seed],
    sampled_pixels: usize,
    mode: Mode,
    background: QuantizedRgb,
    limits: AnchorLimits,
    slots: &[Option<QuantizedRgb>],
) -> [AnsiMatch; FAMILIES.len()] {
    std::array::from_fn(|i| {
        AnsiMatch::build(
            FAMILIES[i],
            seeds,
            sampled_pixels,
            mode,
            background,
            limits,
            slots.get(i + 1).copied().flatten(),
        )
    })
}

/// A small chroma increase is worthwhile only if the finished ANSI row still works together.
pub(super) fn emphasize(
    matches: &mut [AnsiMatch; FAMILIES.len()],
    family: usize,
    background: QuantizedRgb,
    limits: AnchorLimits,
) -> bool {
    let entry = &matches[family];
    if entry.authored_normal {
        return false;
    }
    let normal = Oklcha::from(entry.normal);
    let anchor = Oklcha::from(entry.anchor);
    let target = Oklcha {
        chroma: normal.chroma + ACCENT_CHROMA_BOOST,
        ..normal
    };
    let color = QuantizedRgb::from_oklch_gamut_mapped(target);
    let lch = Oklcha::from(color);
    let shift = Shift::between(anchor, lch);
    let contrast = color.contrast(background);
    if lch.chroma <= normal.chroma + 0.003
        || !shift.within(Shift::limits(anchor, limits))
        || contrast < ANSI_CONTRAST
    {
        return false;
    }

    let original = Oklaba::from(entry.normal);
    let promoted = Oklaba::from(color);
    for (index, other) in matches.iter().enumerate() {
        if index != family {
            let other = other.normal.into();
            let separation = promoted.distance(&other);
            if separation < MIN_ACCENT_SEPARATION && separation < original.distance(&other) {
                return false;
            }
        }
    }

    let entry = &mut matches[family];
    entry.normal = color;
    entry.normal_shift = shift;
    entry.normal_contrast = contrast;
    entry.update_bright(background, limits);
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn darkness_and_tiny_unrelated_highlights_do_not_hide_a_compatible_green_seed() {
        let anchor = FAMILIES[1].anchor(Mode::Dark);
        let seeds = [
            Seed::new(QuantizedRgb(135, 135, 135), 600),
            Seed::new(QuantizedRgb(186, 130, 35), 243),
            Seed::new(QuantizedRgb(26, 82, 37), 177),
            Seed::new(QuantizedRgb(12, 232, 36), 4),
        ];
        let matched = match_seed(anchor.into(), &seeds, 1024).unwrap();
        assert_eq!(matched.seed, 2);
        assert!(matched.influence > 0.0);
    }
}
