mod accent;
mod ansi;
mod projection;
mod reference;

use self::{
    accent::AccentAnalysis,
    ansi::AnsiMatch,
    projection::{Projection, Shift, project},
    reference::FAMILIES,
};
use crate::config::{AnchorLimits, PaletteLimits, PartialPalette};
use crate::{Mode, Palette, QuantizedRgb};
use bevy_color::{Oklaba, color_difference::EuclideanDistance};
use serde::Serialize;
use std::{
    cmp::Reverse,
    error::Error,
    fs::File,
    path::Path,
    process::{Command, Stdio},
};

pub const SAMPLE_SIDE: usize = 32;
pub const SAMPLE_BYTES: usize = SAMPLE_SIDE * SAMPLE_SIDE * 3;

pub fn sample_image(path: &Path) -> Result<[u8; SAMPLE_BYTES], Box<dyn Error>> {
    let image = File::open(path)?;
    let result = Command::new(option_env!("TYRIAN_MAGICK").unwrap_or("magick"))
        .args([
            "-[0]",
            "-auto-orient",
            "-colorspace",
            "sRGB",
            "-background",
            "#808080",
            "-alpha",
            "remove",
            "-resize",
            &format!("{SAMPLE_SIDE}x{SAMPLE_SIDE}!"),
            "-depth",
            "8",
            "rgb:-",
        ])
        .stdin(Stdio::from(image))
        .output()?;
    if !result.status.success() {
        return Err(format!(
            "ImageMagick failed: {}",
            String::from_utf8_lossy(&result.stderr).trim()
        )
        .into());
    }
    let pixels: [u8; SAMPLE_BYTES] = result
        .stdout
        .try_into()
        .map_err(|_| "unexpected number of pixels from ImageMagick")?;
    Ok(pixels)
}

const MAX_SEEDS: usize = 6;
const MERGE_DISTANCE: f32 = 0.075;
#[derive(Clone, Copy, Default)]
struct Bin {
    sum: [u32; 3],
    pixels: u32,
}

impl Bin {
    fn add(&mut self, other: Self) {
        for (total, channel) in self.sum.iter_mut().zip(other.sum) {
            *total += channel;
        }
        self.pixels += other.pixels;
    }

    fn color(self) -> QuantizedRgb {
        let [r, g, b] = self.sum.map(|channel| (channel / self.pixels) as u8);
        QuantizedRgb(r, g, b)
    }
}

#[derive(Serialize)]
struct Seed {
    color: QuantizedRgb,
    pixels: u32,
    #[serde(skip)]
    coverage: f64,
    // Distance to the nearest earlier pick. The dominant seed is chosen by coverage alone.
    separation: Option<f32>,
    #[serde(skip)]
    lab: Oklaba,
}

impl Seed {
    fn sampled(color: QuantizedRgb, pixels: u32) -> Self {
        Self::new(
            color,
            pixels,
            f64::from(pixels) / (SAMPLE_SIDE * SAMPLE_SIDE) as f64,
        )
    }

    fn new(color: QuantizedRgb, pixels: u32, coverage: f64) -> Self {
        Self {
            color,
            pixels,
            coverage,
            separation: None,
            lab: color.into(),
        }
    }
}

fn wallpaper_seeds(pixels: &[u8; SAMPLE_BYTES]) -> Vec<Seed> {
    let mut bins = [Bin::default(); 512];
    for pixel in pixels.chunks_exact(3) {
        let [r, g, b] = [pixel[0], pixel[1], pixel[2]];
        let index = usize::from(r / 32) * 64 + usize::from(g / 32) * 8 + usize::from(b / 32);
        bins[index].add(Bin {
            sum: [r.into(), g.into(), b.into()],
            pixels: 1,
        });
    }
    bins.sort_by_key(|bin| Reverse(bin.pixels));
    let mut regions: Vec<Bin> = Vec::new();
    for bin in bins.into_iter().take_while(|bin| bin.pixels > 0) {
        let lab = Oklaba::from(bin.color());
        let closest = regions
            .iter()
            .enumerate()
            .map(|(index, other)| (index, lab.distance(&other.color().into())))
            .min_by(|a, b| a.1.total_cmp(&b.1));
        match closest {
            Some((index, distance)) if distance <= MERGE_DISTANCE => regions[index].add(bin),
            _ => regions.push(bin),
        }
    }
    regions.sort_by_key(|bin| Reverse(bin.pixels));
    let mut remaining: Vec<_> = regions
        .into_iter()
        .map(|bin| Seed::sampled(bin.color(), bin.pixels))
        .collect();
    let mut seeds = vec![remaining.remove(0)];
    while seeds.len() < MAX_SEEDS {
        let mut best = None;
        let mut best_score = 0.0;
        for (index, region) in remaining.iter().enumerate() {
            let separation = seeds
                .iter()
                .map(|seed| region.lab.distance(&seed.lab))
                .fold(f32::INFINITY, f32::min);
            let coverage = region.coverage;
            let score = coverage.sqrt() * f64::from(separation);
            if separation > MERGE_DISTANCE && score > best_score {
                best = Some((index, separation));
                best_score = score;
            }
        }
        let Some((index, separation)) = best else {
            break;
        };
        let mut seed = remaining.remove(index);
        seed.separation = Some(separation);
        seeds.push(seed);
    }
    seeds
}

fn median_lightness(pixels: &[u8; SAMPLE_BYTES]) -> f32 {
    let mut values: [f32; SAMPLE_SIDE * SAMPLE_SIDE] = std::array::from_fn(|index| {
        let i = 3 * index;
        Oklaba::from(QuantizedRgb(pixels[i], pixels[i + 1], pixels[i + 2])).lightness
    });
    values.sort_unstable_by(f32::total_cmp);
    let middle = values.len() / 2;
    (values[middle - 1] + values[middle]) / 2.0
}

#[derive(Serialize)]
struct SurfaceMatch {
    anchor: QuantizedRgb,
    candidate: usize,
    color: QuantizedRgb,
    shift: Shift,
    limits: AnchorLimits,
}

impl SurfaceMatch {
    fn build(
        anchor: QuantizedRgb,
        seeds: &[Seed],
        candidate: usize,
        limits: AnchorLimits,
        against: QuantizedRgb,
        image_lightness: Option<f32>,
    ) -> Self {
        let color = project(
            anchor,
            seeds[candidate].color,
            limits,
            against,
            Projection::Surface { image_lightness },
        );
        Self {
            anchor,
            candidate,
            color,
            shift: Shift::between(anchor.into(), color.into()),
            limits,
        }
    }
}

#[derive(Serialize)]
pub struct WallpaperAnalysis {
    pub palette: Palette,
    seed: QuantizedRgb,
    sampled_pixels: usize,
    median_lightness: f32,
    candidates: Vec<Seed>,
    matches: [AnsiMatch; FAMILIES.len()],
    accent: AccentAnalysis,
    limits: AnchorLimits,
    background_match: SurfaceMatch,
    foreground_match: SurfaceMatch,
}

pub fn analyze_wallpaper(pixels: &[u8; SAMPLE_BYTES], mode: Mode) -> WallpaperAnalysis {
    analyze_wallpaper_tuned(pixels, mode, PaletteLimits::default())
}

pub fn analyze_wallpaper_tuned(
    pixels: &[u8; SAMPLE_BYTES],
    mode: Mode,
    limits: impl Into<PaletteLimits>,
) -> WallpaperAnalysis {
    synthesize(
        wallpaper_seeds(pixels),
        mode,
        SAMPLE_SIDE * SAMPLE_SIDE,
        median_lightness(pixels),
        limits.into(),
        None,
    )
}

pub fn analyze_seed(seed: QuantizedRgb, mode: Mode) -> WallpaperAnalysis {
    analyze_seed_tuned(seed, mode, PaletteLimits::default())
}

pub fn analyze_seed_tuned(
    seed: QuantizedRgb,
    mode: Mode,
    limits: impl Into<PaletteLimits>,
) -> WallpaperAnalysis {
    synthesize(
        vec![Seed::new(seed, 0, 1.0)],
        mode,
        0,
        Oklaba::from(seed).lightness,
        limits.into(),
        None,
    )
}

/// Stable ranking preserves declaration order when weights tie.
pub(crate) fn from_authored_seeds(preset: &PartialPalette, limits: PaletteLimits) -> Palette {
    let mut ranked = preset.seeds.clone();
    ranked.sort_by(|a, b| b.weight().total_cmp(&a.weight()));
    let first = ranked[0];
    // Scale before summing so any finite positive weights can be normalized.
    let total: f64 = ranked.iter().map(|s| s.weight() / first.weight()).sum();
    let candidates = ranked
        .iter()
        .map(|s| Seed::new(s.color, 0, (s.weight() / first.weight()) / total))
        .collect();
    synthesize(
        candidates,
        preset.mode.unwrap_or_default(),
        0,
        Oklaba::from(first.color).lightness,
        limits,
        Some(preset),
    )
    .palette
}

fn synthesize(
    candidates: Vec<Seed>,
    mode: Mode,
    sampled_pixels: usize,
    median_lightness: f32,
    limits: PaletteLimits,
    preset: Option<&PartialPalette>,
) -> WallpaperAnalysis {
    let seed = candidates[0].color;
    let surfaces = reference::surfaces(mode);
    let background_match = SurfaceMatch::build(
        surfaces.background,
        &candidates,
        0,
        limits.background,
        preset
            .and_then(|p| p.foreground)
            .unwrap_or(surfaces.foreground),
        Some(median_lightness),
    );
    let background = preset
        .and_then(|p| p.background)
        .unwrap_or(background_match.color);
    let foreground_match = SurfaceMatch::build(
        surfaces.foreground,
        &candidates,
        0,
        limits.foreground,
        background,
        None,
    );
    let foreground = preset
        .and_then(|p| p.foreground)
        .unwrap_or(foreground_match.color);
    let slots = preset.map_or(&[][..], |p| p.ansi.as_slice());
    let mut matches = ansi::build(&candidates, mode, background, limits.ansi, slots);
    let accent = accent::select(
        &candidates,
        &mut matches,
        background,
        surfaces.ink,
        limits.ansi,
    );
    let mut ansi = [background; 16];
    ansi[7] = foreground;
    ansi[8] = background.readable_on(background, foreground, reference::MUTED_CONTRAST);
    ansi[15] = surfaces.ink;
    for (index, entry) in matches.iter().enumerate() {
        ansi[index + 1] = entry.normal;
        ansi[index + 9] = entry.bright;
    }
    for (slot, supplied) in ansi.iter_mut().zip(slots) {
        if let Some(color) = supplied {
            *slot = *color;
        }
    }
    let seeds: Vec<_> = candidates.iter().map(|s| s.color).collect();
    let primary = preset.and_then(|p| p.accent).unwrap_or(accent.color);
    let palette = Palette {
        name: "Wallpaper".into(),
        mode,
        background,
        foreground,
        accent: primary,
        ansi,
        desktop: match preset {
            Some(p) => {
                let weighted: Vec<_> = candidates.iter().map(|s| (s.color, s.coverage)).collect();
                crate::desktop::authored(p, &weighted, mode, primary)
            }
            None => crate::desktop::complete(Default::default(), seed, mode),
        },
        editor: preset.and_then(|p| p.editor).unwrap_or_default().resolve(
            background,
            foreground,
            Some(seed),
        ),
        seeds,
    };
    WallpaperAnalysis {
        palette,
        seed,
        sampled_pixels,
        median_lightness,
        candidates,
        matches,
        accent,
        limits: limits.ansi,
        background_match,
        foreground_match,
    }
}

#[cfg(test)]
mod tests {
    use super::projection::hue_delta;
    use super::*;
    use bevy_color::Oklcha;

    #[test]
    fn image_median_moves_background_in_both_modes_and_ignores_small_highlights() {
        let dark = [45; SAMPLE_BYTES];
        let light = [225; SAMPLE_BYTES];
        let mut highlighted = dark;
        highlighted[..32 * 3].fill(255);
        for mode in [Mode::Dark, Mode::Light] {
            let dim = analyze_wallpaper(&dark, mode);
            let bright = analyze_wallpaper(&light, mode);
            let spot = analyze_wallpaper(&highlighted, mode);
            assert!(
                Oklaba::from(bright.palette.background).lightness
                    > Oklaba::from(dim.palette.background).lightness
            );
            assert_eq!(dim.median_lightness, spot.median_lightness);
            assert_eq!(dim.palette.background, spot.palette.background);
        }
    }

    #[test]
    fn dominant_region_then_a_small_distinct_highlight() {
        let mut pixels = [0; SAMPLE_BYTES];
        for (index, pixel) in pixels.chunks_exact_mut(3).enumerate() {
            pixel.copy_from_slice(match index {
                0..770 => &[72, 72, 72],
                770..1012 => &[100, 100, 100],
                _ => &[255, 250, 55],
            });
        }
        let analysis = analyze_wallpaper(&pixels, Mode::Dark);
        let seeds = &analysis.candidates;
        assert_eq!(
            analysis.palette.seeds,
            seeds.iter().map(|s| s.color).collect::<Vec<_>>()
        );
        assert_eq!(seeds.len(), 3);
        assert_eq!(
            (seeds[0].color, seeds[0].pixels),
            (QuantizedRgb(72, 72, 72), 770)
        );
        assert_eq!(
            (seeds[1].color, seeds[1].pixels),
            (QuantizedRgb(255, 250, 55), 12)
        );
        assert_eq!(seeds[0].separation, None);
        for i in 1..seeds.len() {
            let nearest = seeds[..i]
                .iter()
                .map(|other| other.lab.distance(&seeds[i].lab))
                .fold(f32::INFINITY, f32::min);
            assert_eq!(seeds[i].separation, Some(nearest));
        }
    }

    #[test]
    fn zero_limits_return_the_literal_anchors_in_both_modes() {
        let seed = QuantizedRgb(29, 60, 109);
        for mode in [Mode::Dark, Mode::Light] {
            let analysis =
                analyze_seed_tuned(seed, mode, AnchorLimits::new(0.0, 0.0, 0.0).unwrap());
            let anchors = FAMILIES.map(|family| family.anchor(mode));
            assert_eq!(analysis.palette.ansi[1..7], anchors);
            assert_eq!(analysis.palette.ansi[9..15], anchors);
            let ordinary = analyze_seed(seed, mode).palette;
            assert_eq!(analysis.palette.background, ordinary.background);
            assert_eq!(analysis.palette.foreground, ordinary.foreground);
            assert_eq!(analysis.palette.seeds, [seed]);
            assert_eq!(analysis.palette.desktop, ordinary.desktop);
        }
    }

    #[test]
    fn independent_limits_hold_on_final_rgb_for_both_ansi_rows() {
        let seed = QuantizedRgb(193, 117, 55);
        for (h, c, l) in [
            (9.0, 0.04, 0.08),
            (0.0, 0.10, 0.15),
            (22.0, 0.0, 0.18),
            (33.0, 0.10, 0.0),
        ] {
            let limits = AnchorLimits::new(h, c, l).unwrap();
            for mode in [Mode::Dark, Mode::Light] {
                let analysis = analyze_seed_tuned(seed, mode, limits);
                for (i, entry) in analysis.matches.iter().enumerate() {
                    assert_eq!(entry.normal, analysis.palette.ansi[i + 1]);
                    assert_eq!(entry.bright, analysis.palette.ansi[i + 9]);
                    for rgb in [entry.normal, entry.bright] {
                        let anchor = Oklcha::from(entry.anchor);
                        let shade = Oklcha::from(rgb);
                        assert!(
                            hue_delta(f64::from(shade.hue), f64::from(anchor.hue)).abs()
                                <= if h == 0.0 { 0.35 } else { h }
                        );
                        assert!(
                            (f64::from(shade.chroma) - f64::from(anchor.chroma)).abs()
                                <= if c == 0.0 { 0.0015 } else { c }
                        );
                        assert!(
                            (f64::from(shade.lightness) - f64::from(anchor.lightness)).abs()
                                <= if l == 0.0 { 0.0015 } else { l }
                        );
                    }
                    assert!(
                        entry.bright.contrast(analysis.palette.background) >= entry.normal_contrast
                    );
                }
            }
        }
    }

    #[test]
    fn surface_limits_pin_each_role_independently_in_both_modes() {
        let zero = AnchorLimits::new(0.0, 0.0, 0.0).unwrap();
        let seed = QuantizedRgb(196, 111, 62);
        for (mode, base, text) in [
            (
                Mode::Dark,
                QuantizedRgb(16, 18, 25),
                QuantizedRgb(182, 181, 173),
            ),
            (
                Mode::Light,
                QuantizedRgb(249, 246, 238),
                QuantizedRgb(65, 64, 72),
            ),
        ] {
            let ordinary = analyze_seed(seed, mode).palette;
            let pinned_bg = analyze_seed_tuned(
                seed,
                mode,
                PaletteLimits {
                    background: zero,
                    ..PaletteLimits::default()
                },
            )
            .palette;
            let pinned_fg = analyze_seed_tuned(
                seed,
                mode,
                PaletteLimits {
                    foreground: zero,
                    ..PaletteLimits::default()
                },
            )
            .palette;
            assert_eq!(pinned_bg.background, base);
            assert_eq!(pinned_fg.foreground, text);
            assert_ne!(ordinary.background, base);
            assert_ne!(ordinary.foreground, text);
            assert_eq!(pinned_fg.background, ordinary.background);
            let both = analyze_seed_tuned(
                seed,
                mode,
                PaletteLimits {
                    background: zero,
                    foreground: zero,
                    ..PaletteLimits::default()
                },
            )
            .palette;
            assert_eq!(both.ansi[1..7], pinned_bg.ansi[1..7]);
            assert_eq!(pinned_fg.ansi[1..7], ordinary.ansi[1..7]);
            assert_eq!(pinned_bg.ansi[0], base);
            assert_eq!(pinned_fg.ansi[7], text);
        }
    }

    #[test]
    fn background_can_follow_a_distant_hue_and_both_surfaces_respect_their_caps() {
        let seed = QuantizedRgb(192, 100, 46);
        let foreground = AnchorLimits::new(18.0, 0.02, 0.07).unwrap();
        let generate = |hue| {
            analyze_seed_tuned(
                seed,
                Mode::Dark,
                PaletteLimits {
                    background: AnchorLimits::new(hue, 0.04, 0.03).unwrap(),
                    foreground,
                    ..PaletteLimits::default()
                },
            )
        };
        let locked = generate(0.0);
        let wide = generate(180.0);
        assert!(locked.background_match.shift.hue.abs() <= 0.35);
        assert!(wide.background_match.shift.hue.abs() > 90.0);
        assert!(
            hue_delta(
                f64::from(Oklcha::from(wide.palette.background).hue),
                f64::from(Oklcha::from(seed).hue)
            )
            .abs()
                < 15.0
        );
        for surface in [&wide.background_match, &wide.foreground_match] {
            let anchor = Oklcha::from(surface.anchor);
            let color = Oklcha::from(surface.color);
            assert!(
                hue_delta(f64::from(anchor.hue), f64::from(color.hue)).abs() <= surface.limits.hue
            );
            assert!(
                (f64::from(color.chroma) - f64::from(anchor.chroma)).abs()
                    <= surface.limits.chroma.at(f64::from(anchor.chroma))
            );
            assert!(
                (f64::from(color.lightness) - f64::from(anchor.lightness)).abs()
                    <= surface.limits.lightness
            );
        }
    }

    #[test]
    fn text_stays_readable_with_wide_surface_limits() {
        let wide = AnchorLimits::new(180.0, 0.4, 1.0).unwrap();
        for mode in [Mode::Dark, Mode::Light] {
            for seed in [
                QuantizedRgb::BLACK,
                QuantizedRgb::WHITE,
                QuantizedRgb(128, 128, 128),
                QuantizedRgb(148, 77, 166),
            ] {
                let palette = analyze_seed_tuned(
                    seed,
                    mode,
                    PaletteLimits {
                        background: wide,
                        foreground: wide,
                        ..PaletteLimits::default()
                    },
                )
                .palette;
                assert!(palette.background.contrast(palette.foreground) >= 7.0);
                assert!(palette.accent.contrast(palette.background) >= 4.5);
            }
        }
    }

    #[test]
    fn default_text_and_ansi_balance_on_dark_and_light_surfaces() {
        for (seed, mode) in [
            (QuantizedRgb(23, 34, 53), Mode::Dark),
            (QuantizedRgb(223, 223, 223), Mode::Light),
        ] {
            let analysis = analyze_seed(seed, mode);
            let text_contrast = analysis
                .palette
                .foreground
                .contrast(analysis.palette.background);
            assert!((7.0..=11.0).contains(&text_contrast));
            for entry in analysis.matches {
                assert!(
                    entry.normal_contrast >= 4.5,
                    "{}: {}",
                    entry.family,
                    entry.normal_contrast
                );
                assert!(
                    entry.bright.contrast(analysis.palette.background) >= entry.normal_contrast
                );
            }
        }
    }

    #[test]
    fn gray_seed_preserves_the_reference_colors() {
        let analysis = analyze_wallpaper(&[128; SAMPLE_BYTES], Mode::Light);
        assert_eq!(analysis.candidates.len(), 1);
        assert_eq!(analysis.candidates[0].pixels, 1024);
        let reference = FAMILIES.map(|family| family.anchor(Mode::Light));
        assert_eq!(analysis.palette.ansi[1..7], reference);
        assert_eq!(
            analysis.palette.accent,
            reference[reference::REFERENCE_ACCENT]
        );
    }
    #[test]
    fn distinct_amber_beats_a_muted_blue_background_and_tiny_red_speck() {
        let mut pixels = [0; SAMPLE_BYTES];
        for (n, pixel) in pixels.chunks_exact_mut(3).enumerate() {
            pixel.copy_from_slice(match n {
                0..900 => &[70, 77, 90],
                900..1012 => &[201, 141, 62],
                _ => &[244, 36, 49],
            });
        }
        for mode in [Mode::Dark, Mode::Light] {
            let result = analyze_wallpaper(&pixels, mode);
            assert_eq!(result.seed, QuantizedRgb(70, 77, 90));
            assert_eq!(result.palette.accent, result.palette.ansi[3]);
            assert!(result.palette.accent.contrast(result.palette.background) >= 4.5);
            let trace = serde_json::to_value(&result.accent).unwrap();
            let seed = trace["selected_seed"].as_u64().unwrap() as usize;
            assert_eq!(result.candidates[seed].color, QuantizedRgb(201, 141, 62));
            assert!(
                trace["candidates"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .any(|candidate| candidate["status"] == "too_small")
            );
        }
    }
}
