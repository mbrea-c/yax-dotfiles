//! Project a target into the anchor's allowed OKLCH range and the sRGB gamut.

use crate::{QuantizedRgb, config::AnchorLimits};
use bevy_color::{Oklaba, Oklcha, color_difference::EuclideanDistance};
use serde::Serialize;

pub(super) const ANSI_CONTRAST: f64 = 4.8;
const NEUTRAL_CHROMA: f32 = 0.005;
const HUE_ROUNDING: f64 = 0.35;
const CHANNEL_ROUNDING: f64 = 0.0015;

pub(super) fn hue_delta(from: f64, to: f64) -> f64 {
    (to - from + 180.0).rem_euclid(360.0) - 180.0
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
pub(super) struct Shift {
    pub(super) hue: f64,
    pub(super) chroma: f64,
    pub(super) lightness: f64,
}

impl Shift {
    pub(super) fn between(anchor: Oklcha, color: Oklcha) -> Self {
        Self {
            hue: if color.chroma < NEUTRAL_CHROMA {
                0.0
            } else {
                hue_delta(f64::from(anchor.hue), f64::from(color.hue))
            },
            chroma: f64::from(color.chroma) - f64::from(anchor.chroma),
            lightness: f64::from(color.lightness) - f64::from(anchor.lightness),
        }
    }

    pub(super) fn limits(anchor: Oklcha, limits: AnchorLimits) -> Self {
        Self {
            hue: limits.hue,
            chroma: limits.chroma.at(f64::from(anchor.chroma)),
            lightness: limits.lightness,
        }
    }

    pub(super) fn within(self, limits: Self) -> bool {
        fits(
            self.hue,
            (-limits.hue, limits.hue),
            limits.hue,
            HUE_ROUNDING,
        ) && fits(
            self.chroma,
            (-limits.chroma, limits.chroma),
            limits.chroma,
            CHANNEL_ROUNDING,
        ) && fits(
            self.lightness,
            (-limits.lightness, limits.lightness),
            limits.lightness,
            CHANNEL_ROUNDING,
        )
    }

    fn bounded(self, caps: Shift) -> Self {
        Self {
            hue: self.hue.clamp(-caps.hue, caps.hue),
            chroma: self.chroma.clamp(-caps.chroma, caps.chroma),
            lightness: self.lightness.clamp(-caps.lightness, caps.lightness),
        }
    }
}

// Allow for sRGB byte rounding when a coordinate is locked.
fn fits(value: f64, bounds: (f64, f64), cap: f64, rounding: f64) -> bool {
    if bounds == (0.0, 0.0) {
        let tolerance = if cap == 0.0 {
            rounding
        } else {
            rounding.min(cap)
        };
        value.abs() <= tolerance
    } else {
        (bounds.0..=bounds.1).contains(&value)
    }
}

pub(super) enum Projection {
    Ansi,
    Bright { normal: QuantizedRgb, contrast: f64 },
    Surface { image_lightness: Option<f32> },
}

// Find the closest encodable shade to the target that meets the role's contrast
// target. If the bounds prevent reaching it, prefer the best contrast available.
pub(super) fn project(
    anchor: QuantizedRgb,
    target: QuantizedRgb,
    limits: AnchorLimits,
    background: QuantizedRgb,
    projection: Projection,
) -> QuantizedRgb {
    let origin = Oklaba::from(anchor);
    let anchor_lch = Oklcha::from(origin);
    let anchor_h = f64::from(anchor_lch.hue);
    let anchor_c = f64::from(anchor_lch.chroma);
    let anchor_l = f64::from(anchor_lch.lightness);
    let caps = Shift::limits(anchor_lch, limits);
    if caps.hue == 0.0 && caps.chroma == 0.0 && caps.lightness == 0.0 {
        return anchor;
    }
    let target_lab = Oklaba::from(target);
    let image_lightness = match projection {
        Projection::Surface { image_lightness } => image_lightness,
        _ => None,
    };
    let mut delta = Shift::between(anchor_lch, target_lab.into());
    if let Some(lightness) = image_lightness {
        // Map the image midpoint to the mode reference and the endpoints to the caps.
        let offset = (2.0 * f64::from(lightness) - 1.0) * caps.lightness;
        delta.lightness = (anchor_l + offset).clamp(0.0, 1.0) - anchor_l;
    }
    let travel = delta.bounded(caps);
    let target_c = anchor_c + travel.chroma;
    let target_l = anchor_l + travel.lightness;
    let (ideal, contrast_goal, mut best) = match projection {
        Projection::Ansi => (target_lab, ANSI_CONTRAST, anchor),
        Projection::Bright { normal, contrast } => (target_lab, contrast, normal),
        // Background and foreground borrow the seed's hue at their own tonal level.
        Projection::Surface { .. } => (
            Oklcha::lch(
                target_l as f32,
                target_c as f32,
                (anchor_h + travel.hue) as f32,
            )
            .into(),
            7.0,
            anchor,
        ),
    };
    if image_lightness.is_none() && travel == delta && target.contrast(background) >= contrast_goal
    {
        return target;
    }
    let hue_bounds = (travel.hue.min(0.0), travel.hue.max(0.0));
    // Text may need to move past the target in lightness to remain legible.
    // Keep the same hue family and respect the configured lightness cap.
    let contrast_travel = match projection {
        Projection::Surface { .. } => 0.0,
        _ if background.contrast(QuantizedRgb::WHITE)
            >= background.contrast(QuantizedRgb::BLACK) =>
        {
            caps.lightness
        }
        _ => -caps.lightness,
    };
    let light_travel = (
        travel.lightness.min(contrast_travel).min(0.0),
        travel.lightness.max(contrast_travel).max(0.0),
    );
    let light_bounds = (
        (anchor_l + light_travel.0).max(0.0),
        (anchor_l + light_travel.1).min(1.0),
    );
    let mut min_chroma = anchor_c.min(target_c);
    let max_chroma = anchor_c.max(target_c);
    let ideal_lch = Oklcha::from(ideal);
    let rank = |rgb: QuantizedRgb, lab: Oklaba| {
        (
            (contrast_goal - rgb.contrast(background)).max(0.0),
            lab.distance(&ideal),
        )
    };
    let mut best_rank = rank(best, best.into());
    let initial = Oklcha::from(best);
    let mut center = (
        hue_delta(anchor_h, f64::from(initial.hue)).clamp(hue_bounds.0, hue_bounds.1),
        f64::from(initial.lightness).clamp(light_bounds.0, light_bounds.1),
    );

    // The clamped point may lie outside sRGB, especially at a pure primary.
    // Include the endpoints, then refine around the nearest encodable shade.
    let mut hue_range = hue_bounds;
    let mut light_range = light_bounds;
    let mut chroma_steps = 1;
    for _ in 0..4 {
        let hue_step = (hue_range.1 - hue_range.0) / 8.0;
        let light_step = (light_range.1 - light_range.0) / 12.0;
        for hi in 0..=8 {
            let h = hue_range.0 + f64::from(hi) * hue_step;
            let hue = anchor_h + h;
            // At a given hue this is the target's projection onto the chroma axis in OKLab.
            let projected_c = f64::from(ideal_lch.chroma)
                * hue_delta(hue, f64::from(ideal_lch.hue)).to_radians().cos();
            let c = projected_c.clamp(min_chroma, max_chroma);
            let (start_c, span) = if chroma_steps == 1 {
                (c, (anchor_c - c).clamp(-0.0015, 0.0015))
            } else {
                (min_chroma, max_chroma - min_chroma)
            };
            for li in 0..=12 {
                let l = light_range.0 + f64::from(li) * light_step;
                for ci in 0..=chroma_steps {
                    let chroma = start_c + span * f64::from(ci) / f64::from(chroma_steps);
                    let rgb = QuantizedRgb::from_oklch_gamut_mapped(Oklcha::lch(
                        l as f32,
                        chroma as f32,
                        hue as f32,
                    ));
                    let lab = Oklaba::from(rgb);
                    let actual = Shift::between(anchor_lch, lab.into());
                    let chroma_bounds = (min_chroma - anchor_c, max_chroma - anchor_c);
                    if !fits(actual.hue, hue_bounds, caps.hue, HUE_ROUNDING)
                        || !fits(actual.chroma, chroma_bounds, caps.chroma, CHANNEL_ROUNDING)
                        || !fits(
                            actual.lightness,
                            light_travel,
                            caps.lightness,
                            CHANNEL_ROUNDING,
                        )
                    {
                        continue;
                    }
                    let score = rank(rgb, lab);
                    if score < best_rank {
                        best = rgb;
                        best_rank = score;
                        center = (h, l);
                    }
                }
            }
        }
        // When hue or lightness is tightly constrained, rounding at the projected
        // chroma can reject every shade. Search inside the permitted chroma
        // interval before falling back to a fully saturated anchor.
        if chroma_steps == 1
            && caps.chroma > 0.0
            && matches!(projection, Projection::Ansi)
            && (best == anchor || best_rank.0 > 0.0)
        {
            if best_rank.0 > 0.0 {
                // A vivid target can be out of gamut at the lightness needed for contrast.
                min_chroma = (anchor_c - caps.chroma).max(0.0);
            }
            chroma_steps = 64;
            continue;
        }
        chroma_steps = 1;
        hue_range = (
            (center.0 - hue_step).max(hue_bounds.0),
            (center.0 + hue_step).min(hue_bounds.1),
        );
        light_range = (
            (center.1 - light_step).max(light_bounds.0),
            (center.1 + light_step).min(light_bounds.1),
        );
    }
    best
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn brightness_allows_movement_in_the_seed_direction_and_stops_at_the_seed() {
        let anchor = QuantizedRgb(255, 0, 0);
        let origin = Oklaba::from(anchor);
        for color in [QuantizedRgb(128, 30, 24), QuantizedRgb(255, 160, 140)] {
            let target = Oklaba::from(color);
            let generate = |limit| {
                project(
                    anchor,
                    color,
                    AnchorLimits::new(180.0, 0.4, limit).unwrap(),
                    if color.0 < 255 {
                        QuantizedRgb::WHITE
                    } else {
                        QuantizedRgb::BLACK
                    },
                    Projection::Ansi,
                )
            };
            let tight = Oklaba::from(generate(0.03));
            let loose = Oklaba::from(generate(0.09));
            let toward = (target.lightness - origin.lightness).signum();
            assert!((tight.lightness - origin.lightness) * toward > 0.0);
            assert!((loose.lightness - tight.lightness) * toward > 0.04);
            assert!(loose.distance(&target) < tight.distance(&target));
            assert_eq!(generate(0.7), color);
            assert_eq!(generate(1.0), color);
        }
        let wide = AnchorLimits::new(120.0, 0.3, 0.9).unwrap();
        assert_eq!(
            project(
                anchor,
                anchor,
                wide,
                QuantizedRgb::BLACK,
                Projection::Bright {
                    normal: anchor,
                    contrast: ANSI_CONTRAST
                }
            ),
            anchor
        );
    }
}
