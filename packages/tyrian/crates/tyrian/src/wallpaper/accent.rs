//! Pick an accent using image evidence and the actual displayable ANSI shades.

use super::{
    Seed,
    ansi::{self, AnsiMatch},
    projection::hue_delta,
    reference::{FAMILIES, REFERENCE_ACCENT},
};
use crate::{QuantizedRgb, config::AnchorLimits, palette::MIN_EDITOR_TINT_CHROMA};
use bevy_color::Oklcha;
use serde::Serialize;

const MIN_COVERAGE: f64 = 0.03;
const MIN_CHROMA: f32 = 0.04;
const MAX_HUE_ERROR: f64 = 35.0;
const MIN_CONTRAST: f64 = 4.5;
const SEPARATION_WEIGHT: f64 = 0.65;
const MAX_HUE_GROUP_BONUS: f64 = 0.20;
const MIN_HUE_AGREEMENT: f64 = 0.65;

// Measure the other seeds' agreement on the hue circle. Weight each by its
// area and chroma so near-grays and tiny regions have little say.
fn hue_group_bonus(index: usize, seeds: &[Seed], sampled_pixels: usize) -> f64 {
    let (mut x, mut y, mut total_weight, mut regions) = (0.0, 0.0, 0.0, 0);
    for (other, seed) in seeds.iter().enumerate() {
        let coverage = seed.coverage(sampled_pixels);
        if other == index || coverage < MIN_COVERAGE {
            continue;
        }
        let lch = Oklcha::from(seed.lab);
        let weight = coverage * f64::from((lch.chroma - MIN_CHROMA / 2.0).max(0.0));
        if weight == 0.0 {
            continue;
        }
        let (sin, cos) = f64::from(lch.hue).to_radians().sin_cos();
        x += weight * cos;
        y += weight * sin;
        total_weight += weight;
        regions += 1;
    }
    if regions < 2 {
        return 0.0;
    }

    let agreement = x.hypot(y) / total_weight;
    let cohesion = ((agreement - MIN_HUE_AGREEMENT) / (1.0 - MIN_HUE_AGREEMENT)).clamp(0.0, 1.0);
    let group_hue = y.atan2(x);
    let seed_hue = f64::from(Oklcha::from(seeds[index].lab).hue).to_radians();
    let hue_difference = (1.0 - (seed_hue - group_hue).cos()) / 2.0;
    MAX_HUE_GROUP_BONUS * cohesion * hue_difference
}

#[derive(Serialize)]
#[serde(tag = "status", rename_all = "snake_case")]
enum Evidence {
    TooSmall,
    TooNeutral,
    NoReadableMatch,
    Eligible {
        family: usize,
        swatch: QuantizedRgb,
        hue_error: f64,
        contrast: f64,
        score: f64,
        hue_group_bonus: f64,
    },
}

#[derive(Serialize)]
struct Candidate {
    coverage: f64,
    chroma: f32,
    separation: f32,
    #[serde(flatten)]
    evidence: Evidence,
}

#[derive(Serialize)]
pub(super) struct AccentAnalysis {
    pub(super) color: QuantizedRgb,
    selected_seed: Option<usize>,
    family: usize,
    emphasized: bool,
    tinted_fallback: bool,
    candidates: Vec<Candidate>,
}

impl Candidate {
    fn evaluate(
        index: usize,
        seeds: &[Seed],
        sampled_pixels: usize,
        matches: &[AnsiMatch; FAMILIES.len()],
    ) -> Self {
        let seed = &seeds[index];
        let dominant = &seeds[0];
        let lch = Oklcha::from(seed.lab);
        let coverage = seed.coverage(sampled_pixels);
        // Ignore lightness in the color difference. A gray shadow is still gray.
        let separation = (seed.lab.a - dominant.lab.a).hypot(seed.lab.b - dominant.lab.b);
        let evidence = if coverage < MIN_COVERAGE {
            Evidence::TooSmall
        } else if lch.chroma < MIN_CHROMA {
            Evidence::TooNeutral
        } else {
            let hue_group_bonus = hue_group_bonus(index, seeds, sampled_pixels);
            matches
                .iter()
                .enumerate()
                .filter_map(|(family, entry)| {
                    let swatch = Oklcha::from(entry.normal);
                    let hue_error = hue_delta(lch.hue.into(), swatch.hue.into()).abs();
                    if entry.normal_contrast < MIN_CONTRAST
                        || swatch.chroma < MIN_CHROMA
                        || hue_error >= MAX_HUE_ERROR
                    {
                        return None;
                    }
                    let hue_fit = 1.0 - hue_error / MAX_HUE_ERROR;
                    let chroma = f64::from(lch.chroma.min(swatch.chroma));
                    let score = coverage.sqrt()
                        * (chroma + SEPARATION_WEIGHT * f64::from(separation))
                        * hue_fit
                        * (1.0 + hue_group_bonus);
                    Some(Evidence::Eligible {
                        family,
                        swatch: entry.normal,
                        hue_error,
                        contrast: entry.normal_contrast,
                        score,
                        hue_group_bonus,
                    })
                })
                .max_by(|a, b| a.score().total_cmp(&b.score()))
                .unwrap_or(Evidence::NoReadableMatch)
        };
        Self {
            coverage,
            chroma: lch.chroma,
            separation,
            evidence,
        }
    }
}

impl Evidence {
    fn score(&self) -> f64 {
        match self {
            Self::Eligible { score, .. } => *score,
            _ => 0.0,
        }
    }
}

pub(super) fn select(
    seeds: &[Seed],
    sampled_pixels: usize,
    matches: &mut [AnsiMatch; FAMILIES.len()],
    background: QuantizedRgb,
    ink: QuantizedRgb,
    limits: AnchorLimits,
) -> AccentAnalysis {
    let candidates: Vec<_> = seeds
        .iter()
        .enumerate()
        .map(|(index, _)| Candidate::evaluate(index, seeds, sampled_pixels, matches))
        .collect();
    let winner = candidates
        .iter()
        .enumerate()
        .filter_map(|(seed, candidate)| match candidate.evidence {
            Evidence::Eligible { family, score, .. } => Some((seed, family, score)),
            _ => None,
        })
        .max_by(|a, b| a.2.total_cmp(&b.2).then_with(|| b.0.cmp(&a.0)));
    let tint = Oklcha::from(seeds[0].lab);
    let tinted_fallback = winner.is_none() && tint.chroma >= MIN_EDITOR_TINT_CHROMA;
    let (selected_seed, family, emphasized, color) = if let Some((seed, family, _)) = winner {
        let emphasized = ansi::emphasize(matches, family, background, limits);
        (Some(seed), family, emphasized, matches[family].normal)
    } else {
        let anchor = matches[REFERENCE_ACCENT].anchor;
        // A quiet but identifiable tint can guide UI accents without changing ANSI.
        let fallback = if tinted_fallback {
            QuantizedRgb::from_oklch_gamut_mapped(Oklcha::lch(
                Oklcha::from(anchor).lightness,
                (tint.chroma * 3.0).clamp(0.045, 0.075),
                tint.hue,
            ))
        } else {
            anchor
        };
        let color = fallback.readable_on(background, ink, MIN_CONTRAST);
        (None, REFERENCE_ACCENT, false, color)
    };
    AccentAnalysis {
        color,
        selected_seed,
        family,
        emphasized,
        tinted_fallback,
        candidates,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_coherent_hue_group_favors_a_distinct_seed_in_either_direction() {
        let blue = Seed::new(QuantizedRgb(48, 92, 149), 450);
        let slate = Seed::new(QuantizedRgb(79, 112, 152), 300);
        let amber = Seed::new(QuantizedRgb(209, 147, 65), 274);
        assert!(hue_group_bonus(2, &[blue, slate, amber], 1024) > 0.10);

        let copper = Seed::new(QuantizedRgb(167, 102, 52), 450);
        let ochre = Seed::new(QuantizedRgb(196, 146, 97), 300);
        let blue = Seed::new(QuantizedRgb(48, 92, 149), 274);
        assert!(hue_group_bonus(2, &[copper, ochre, blue], 1024) > 0.10);
    }

    #[test]
    fn mixed_hues_and_grays_do_not_create_a_group() {
        for other in [QuantizedRgb(140, 140, 140), QuantizedRgb(229, 151, 60)] {
            let seeds = [
                Seed::new(QuantizedRgb(52, 99, 159), 425),
                Seed::new(other, 425),
                Seed::new(QuantizedRgb(173, 73, 115), 174),
            ];
            assert_eq!(hue_group_bonus(2, &seeds, 1024), 0.0);
        }
    }
}
