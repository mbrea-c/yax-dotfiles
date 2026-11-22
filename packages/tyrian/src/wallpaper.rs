use crate::{Mode, Palette, Rgb, oklab::shade};
use bevy_color::{Oklaba, Oklcha, color_difference::EuclideanDistance};
use serde::Serialize;
use std::cmp::Reverse;

pub const SAMPLE_SIDE: usize = 32;
pub const SAMPLE_BYTES: usize = SAMPLE_SIDE * SAMPLE_SIDE * 3;
const MAX_SEEDS: usize = 6;
const MERGE_DISTANCE: f32 = 0.075;
const NEUTRAL_CHROMA: f32 = 0.005;
const ANSI_CONTRAST: f64 = 4.8;

const ANCHORS: [(&str, Rgb); 6] = [
    ("Red", Rgb(255, 0, 0)),
    ("Green", Rgb(0, 255, 0)),
    ("Yellow", Rgb(255, 255, 0)),
    ("Blue", Rgb(0, 0, 255)),
    ("Magenta", Rgb(255, 0, 255)),
    ("Cyan", Rgb(0, 255, 255)),
];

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

    fn color(self) -> Rgb {
        let [r, g, b] = self.sum.map(|channel| (channel / self.pixels) as u8);
        Rgb(r, g, b)
    }
}

#[derive(Serialize)]
struct Seed {
    color: Rgb,
    pixels: u32,
    // Distance to the nearest earlier pick. The dominant seed is chosen by coverage alone.
    separation: Option<f32>,
    #[serde(skip)]
    lab: Oklaba,
}

impl Seed {
    fn new(color: Rgb, pixels: u32) -> Self {
        Self {
            color,
            pixels,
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
        .map(|bin| Seed::new(bin.color(), bin.pixels))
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
            let coverage = f64::from(region.pixels) / (SAMPLE_SIDE * SAMPLE_SIDE) as f64;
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

fn hue_delta(from: f64, to: f64) -> f64 {
    (to - from + 180.0).rem_euclid(360.0) - 180.0
}

#[derive(Clone, Copy, Debug, PartialEq)]
enum ChromaLimit {
    Absolute(f64),
    Percent(f64),
}

impl ChromaLimit {
    fn at(self, anchor_chroma: f64) -> f64 {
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

#[derive(Clone, Copy, Debug, Serialize)]
pub struct Tuning {
    hue: f64,
    chroma: ChromaLimit,
    lightness: f64,
}

impl Tuning {
    pub fn new(hue: f64, chroma: f64, lightness: f64) -> Option<Self> {
        Self::validated(hue, ChromaLimit::Absolute(chroma), lightness)
    }

    fn validated(hue: f64, chroma: ChromaLimit, lightness: f64) -> Option<Self> {
        let valid_chroma = match chroma {
            ChromaLimit::Absolute(value) => (0.0..=0.4).contains(&value),
            ChromaLimit::Percent(value) => (0.0..=100.0).contains(&value),
        };
        ((0.0..=180.0).contains(&hue) && valid_chroma && (0.0..=1.0).contains(&lightness))
            .then_some(Self {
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

    fn at(self, anchor_chroma: f64) -> Shift {
        Shift {
            hue: self.hue,
            chroma: self.chroma.at(anchor_chroma),
            lightness: self.lightness,
        }
    }
}

impl std::str::FromStr for Tuning {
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
        Self::validated(hue, chroma, lightness).ok_or(error)
    }
}

impl Default for Tuning {
    fn default() -> Self {
        Self {
            hue: 15.0,
            chroma: ChromaLimit::Percent(64.0),
            lightness: 0.46,
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct PaletteLimits {
    pub ansi: Tuning,
    pub background: Tuning,
    pub foreground: Tuning,
}

impl PaletteLimits {
    pub fn role_mut(&mut self, role: &str) -> Option<&mut Tuning> {
        match role {
            "ansi" => Some(&mut self.ansi),
            "background" => Some(&mut self.background),
            "foreground" => Some(&mut self.foreground),
            _ => None,
        }
    }
}

impl Default for PaletteLimits {
    fn default() -> Self {
        Self {
            ansi: Tuning::default(),
            background: Tuning {
                hue: 180.0,
                chroma: ChromaLimit::Absolute(0.04),
                lightness: 0.03,
            },
            foreground: Tuning {
                hue: 65.0,
                chroma: ChromaLimit::Absolute(0.03),
                lightness: 0.04,
            },
        }
    }
}

impl From<Tuning> for PaletteLimits {
    fn from(ansi: Tuning) -> Self {
        Self {
            ansi,
            ..Self::default()
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Serialize)]
struct Shift {
    hue: f64,
    chroma: f64,
    lightness: f64,
}

impl Shift {
    fn between(anchor: Oklcha, color: Oklcha) -> Self {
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

#[derive(Serialize)]
struct AnsiMatch {
    family: &'static str,
    anchor: Rgb,
    candidate: usize,
    distance: f32,
    normal: Rgb,
    bright: Rgb,
    normal_shift: Shift,
    bright_shift: Shift,
    normal_contrast: f64,
    bright_contrast: f64,
}

#[derive(Serialize)]
struct SurfaceMatch {
    anchor: Rgb,
    candidate: usize,
    color: Rgb,
    shift: Shift,
    limits: Tuning,
}

impl SurfaceMatch {
    fn build(anchor: Rgb, seeds: &[Seed], candidate: usize, limits: Tuning, against: Rgb) -> Self {
        let color = project(
            anchor,
            &seeds[candidate],
            limits,
            against,
            Projection::Surface,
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
    seed: Rgb,
    sampled_pixels: usize,
    candidates: Vec<Seed>,
    matches: [AnsiMatch; 6],
    limits: Tuning,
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
        limits.into(),
    )
}

pub fn analyze_seed(seed: Rgb, mode: Mode) -> WallpaperAnalysis {
    analyze_seed_tuned(seed, mode, PaletteLimits::default())
}

pub fn analyze_seed_tuned(
    seed: Rgb,
    mode: Mode,
    limits: impl Into<PaletteLimits>,
) -> WallpaperAnalysis {
    synthesize(vec![Seed::new(seed, 0)], mode, 0, limits.into())
}

fn closest_seed(anchor: Oklaba, seeds: &[Seed]) -> (usize, f32) {
    seeds
        .iter()
        .enumerate()
        .map(|(i, seed)| (i, anchor.distance(&seed.lab)))
        .min_by(|a, b| a.1.total_cmp(&b.1))
        .expect("a palette has at least one seed")
}

enum Projection {
    Ansi,
    Bright { normal: Rgb, contrast: f64 },
    Surface,
}

// Find the closest encodable shade to the seed that meets the role's contrast
// target. If the bounds prevent reaching it, prefer the best contrast available.
fn project(anchor: Rgb, seed: &Seed, caps: Tuning, background: Rgb, projection: Projection) -> Rgb {
    let origin = Oklaba::from(anchor);
    let anchor_lch = Oklcha::from(origin);
    let anchor_h = f64::from(anchor_lch.hue);
    let anchor_c = f64::from(anchor_lch.chroma);
    let anchor_l = f64::from(anchor_lch.lightness);
    let caps = caps.at(anchor_c);
    if caps.hue == 0.0 && caps.chroma == 0.0 && caps.lightness == 0.0 {
        return anchor;
    }
    let delta = Shift::between(anchor_lch, seed.lab.into());
    let travel = delta.bounded(caps);
    let target_c = anchor_c + travel.chroma;
    let target_l = anchor_l + travel.lightness;
    let (ideal, contrast_goal, mut best) = match projection {
        Projection::Ansi => (seed.lab, ANSI_CONTRAST, anchor),
        Projection::Bright { normal, contrast } => (seed.lab, contrast, normal),
        // Background and foreground borrow the seed's hue at their own tonal level.
        Projection::Surface => (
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
    if travel == delta && seed.color.contrast(background) >= contrast_goal {
        return seed.color;
    }
    let hue_bounds = (travel.hue.min(0.0), travel.hue.max(0.0));
    // Text may need to move past the seed in lightness to remain legible.
    // Keep the same hue family and respect the configured lightness cap.
    let contrast_travel = match projection {
        Projection::Surface => 0.0,
        _ if background.contrast(Rgb::WHITE) >= background.contrast(Rgb::BLACK) => caps.lightness,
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
    let rank = |rgb: Rgb, lab: Oklaba| {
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
            // At a given hue this is the seed's projection onto the chroma axis in OKLab.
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
                    let rgb = shade(Oklcha::lch(l as f32, chroma as f32, hue as f32));
                    let lab = Oklaba::from(rgb);
                    let actual = Shift::between(anchor_lch, lab.into());
                    let chroma_bounds = (min_chroma - anchor_c, max_chroma - anchor_c);
                    if !fits(actual.hue, hue_bounds, caps.hue, 0.35)
                        || !fits(actual.chroma, chroma_bounds, caps.chroma, 0.0015)
                        || !fits(actual.lightness, light_travel, caps.lightness, 0.0015)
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
                // A vivid seed can be out of gamut at the lightness needed for contrast.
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

fn synthesize(
    candidates: Vec<Seed>,
    mode: Mode,
    sampled_pixels: usize,
    limits: PaletteLimits,
) -> WallpaperAnalysis {
    let seed = candidates[0].color;
    // Slightly tinted anchors give even a locked hue a reproducible direction.
    let (base, text, ink) = match mode {
        Mode::Dark => (Rgb(16, 18, 25), Rgb(182, 181, 173), Rgb::WHITE),
        Mode::Light => (Rgb(249, 246, 238), Rgb(65, 64, 72), Rgb::BLACK),
    };
    let background_match = SurfaceMatch::build(base, &candidates, 0, limits.background, text);
    let background = background_match.color;
    let (text_seed, _) = closest_seed(text.into(), &candidates);
    let foreground_match =
        SurfaceMatch::build(text, &candidates, text_seed, limits.foreground, background);
    let foreground = foreground_match.color;
    let accent = seed.readable_on(background, ink, 4.5);
    let matches = ANCHORS.map(|(family, anchor)| {
        let origin = Oklcha::from(anchor);
        let (candidate, distance) = closest_seed(anchor.into(), &candidates);
        let target = &candidates[candidate];
        let normal = project(anchor, target, limits.ansi, background, Projection::Ansi);
        let normal_contrast = normal.contrast(background);
        let bright = project(
            anchor,
            target,
            limits.ansi,
            background,
            Projection::Bright {
                normal,
                contrast: (normal_contrast + 1.5).max(7.0),
            },
        );
        AnsiMatch {
            family,
            anchor,
            candidate,
            distance,
            normal,
            bright,
            normal_shift: Shift::between(origin, normal.into()),
            bright_shift: Shift::between(origin, bright.into()),
            normal_contrast,
            bright_contrast: bright.contrast(background),
        }
    });
    let mut ansi = [background; 16];
    ansi[7] = foreground;
    ansi[8] = background.mix(ink, 0.42);
    ansi[15] = ink;
    for (index, entry) in matches.iter().enumerate() {
        ansi[index + 1] = entry.normal;
        ansi[index + 9] = entry.bright;
    }
    let palette = Palette {
        name: "Wallpaper".into(),
        mode,
        background,
        foreground,
        accent,
        ansi,
        desktop: crate::desktop::complete(Default::default(), seed, mode),
        seeds: candidates.iter().map(|candidate| candidate.color).collect(),
    };
    WallpaperAnalysis {
        palette,
        seed,
        sampled_pixels,
        candidates,
        matches,
        limits: limits.ansi,
        background_match,
        foreground_match,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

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
        assert_eq!((seeds[0].color, seeds[0].pixels), (Rgb(72, 72, 72), 770));
        assert_eq!((seeds[1].color, seeds[1].pixels), (Rgb(255, 250, 55), 12));
        assert_eq!(seeds[0].separation, None);
        for i in 1..seeds.len() {
            let (_, nearest) = closest_seed(seeds[i].lab, &seeds[..i]);
            assert_eq!(seeds[i].separation, Some(nearest));
        }
    }

    #[test]
    fn nearest_seed_uses_oklab_distance_including_neutrals() {
        let anchor = Oklaba::from(ANCHORS[0].1);
        let dark_red = Rgb(40, 0, 0);
        for closer in [Rgb(255, 70, 45), Rgb(135, 135, 135)] {
            let seeds = [Seed::new(dark_red, 1000), Seed::new(closer, 4)];
            let (index, distance) = closest_seed(anchor, &seeds);
            assert_eq!(index, 1);
            assert_eq!(distance, anchor.distance(&closer.into()));
        }
        assert_eq!(hue_delta(358.0, 2.0), 4.0);
        assert_eq!(hue_delta(2.0, 358.0), -4.0);
    }

    #[test]
    fn zero_limits_return_the_literal_anchors_in_both_modes() {
        let seed = Rgb(29, 60, 109);
        for mode in [Mode::Dark, Mode::Light] {
            let analysis = analyze_seed_tuned(seed, mode, Tuning::new(0.0, 0.0, 0.0).unwrap());
            let anchors = ANCHORS.map(|(_, rgb)| rgb);
            assert_eq!(analysis.palette.ansi[1..7], anchors);
            assert_eq!(analysis.palette.ansi[9..15], anchors);
            let ordinary = analyze_seed(seed, mode).palette;
            assert_eq!(analysis.palette.background, ordinary.background);
            assert_eq!(analysis.palette.foreground, ordinary.foreground);
            assert_eq!(analysis.palette.accent, ordinary.accent);
            assert_eq!(analysis.palette.seeds, [seed]);
            assert_eq!(analysis.palette.desktop, ordinary.desktop);
        }
    }

    #[test]
    fn independent_limits_hold_on_final_rgb_for_both_ansi_rows() {
        let seed = Rgb(193, 117, 55);
        for (h, c, l) in [
            (9.0, 0.04, 0.08),
            (0.0, 0.10, 0.15),
            (22.0, 0.0, 0.18),
            (33.0, 0.10, 0.0),
        ] {
            let limits = Tuning::new(h, c, l).unwrap();
            for mode in [Mode::Dark, Mode::Light] {
                let analysis = analyze_seed_tuned(seed, mode, limits);
                assert!(
                    analysis
                        .matches
                        .iter()
                        .any(|entry| entry.normal != entry.anchor)
                );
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
                    assert!(entry.bright_contrast >= entry.normal_contrast);
                }
            }
        }
    }

    #[test]
    fn surface_limits_pin_each_role_independently_in_both_modes() {
        let zero = Tuning::new(0.0, 0.0, 0.0).unwrap();
        let seed = Rgb(196, 111, 62);
        for (mode, base, text) in [
            (Mode::Dark, Rgb(16, 18, 25), Rgb(182, 181, 173)),
            (Mode::Light, Rgb(249, 246, 238), Rgb(65, 64, 72)),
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
        let seed = Rgb(192, 100, 46);
        let foreground = Tuning::new(18.0, 0.02, 0.07).unwrap();
        let generate = |hue| {
            analyze_seed_tuned(
                seed,
                Mode::Dark,
                PaletteLimits {
                    background: Tuning::new(hue, 0.04, 0.03).unwrap(),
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
        let wide = Tuning::new(180.0, 0.4, 1.0).unwrap();
        for mode in [Mode::Dark, Mode::Light] {
            for seed in [
                Rgb::BLACK,
                Rgb::WHITE,
                Rgb(128, 128, 128),
                Rgb(148, 77, 166),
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
    fn brightness_allows_movement_in_the_seed_direction_and_stops_at_the_seed() {
        let anchor = ANCHORS[0].1;
        let origin = Oklaba::from(anchor);
        for color in [Rgb(128, 30, 24), Rgb(255, 160, 140)] {
            let seed = Seed::new(color, 1);
            let generate = |limit| {
                project(
                    anchor,
                    &seed,
                    Tuning::new(180.0, 0.4, limit).unwrap(),
                    if color.0 < 255 {
                        Rgb::WHITE
                    } else {
                        Rgb::BLACK
                    },
                    Projection::Ansi,
                )
            };
            let tight = Oklaba::from(generate(0.03));
            let loose = Oklaba::from(generate(0.09));
            let toward = (seed.lab.lightness - origin.lightness).signum();
            assert!((tight.lightness - origin.lightness) * toward > 0.0);
            assert!((loose.lightness - tight.lightness) * toward > 0.04);
            assert!(loose.distance(&seed.lab) < tight.distance(&seed.lab));
            assert_eq!(generate(0.7), color);
            assert_eq!(generate(1.0), color);
        }
        let seed = Seed::new(anchor, 1);
        let wide = Tuning::new(120.0, 0.3, 0.9).unwrap();
        assert_eq!(
            project(
                anchor,
                &seed,
                wide,
                Rgb::BLACK,
                Projection::Bright {
                    normal: anchor,
                    contrast: ANSI_CONTRAST
                }
            ),
            anchor
        );
    }

    #[test]
    fn neutral_seeds_mute_both_ansi_rows_while_colorful_seeds_can_match_exactly() {
        for mode in [Mode::Dark, Mode::Light] {
            // These grays include lightnesses close to pure red, cyan and yellow,
            // where rounding the projected chroma used to return the raw anchor.
            for gray in [16, 128, 132, 136, 224, 244] {
                let analysis = analyze_seed(Rgb(gray, gray, gray), mode);
                for entry in analysis.matches {
                    let anchor = Oklcha::from(entry.anchor);
                    for shade in [entry.normal, entry.bright] {
                        let retained = Oklcha::from(shade).chroma / anchor.chroma;
                        assert!(
                            (0.3599..0.47).contains(&retained),
                            "{} for gray {gray}: retained {retained}",
                            entry.family
                        );
                    }
                    assert!(entry.bright_contrast >= entry.normal_contrast);
                }
            }
            let green = match mode {
                Mode::Dark => Rgb(84, 205, 100),
                Mode::Light => Rgb(25, 112, 44),
            };
            assert_eq!(analyze_seed(green, mode).palette.ansi[2], green);
        }
    }

    #[test]
    fn default_text_and_ansi_balance_on_dark_and_light_surfaces() {
        for (seed, mode) in [
            (Rgb(23, 34, 53), Mode::Dark),
            (Rgb(223, 223, 223), Mode::Light),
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
                assert!(entry.bright_contrast >= entry.normal_contrast);
            }
        }
    }

    #[test]
    fn gray_seed_preserves_the_anchors_hues_and_default_limit_units() {
        let analysis = analyze_wallpaper(&[128; SAMPLE_BYTES], Mode::Light);
        assert_eq!(analysis.candidates.len(), 1);
        assert_eq!(analysis.candidates[0].pixels, 1024);
        for entry in analysis.matches {
            assert!(entry.normal_shift.hue.abs() <= 0.35);
            assert!(entry.bright_shift.hue.abs() <= 0.35);
        }
        let explicit: Tuning = "15,64%,0.46".parse().unwrap();
        assert_eq!(explicit.chroma, Tuning::default().chroma);
        let legacy = Tuning::from_percent(100, 100, 100).unwrap();
        assert_eq!(legacy.chroma, ChromaLimit::Absolute(0.12));
        assert_eq!((legacy.hue, legacy.lightness), (15.0, 0.45));
        assert!(Tuning::new(12.0, f64::NAN, 0.3).is_none());
        assert!(Tuning::from_percent(201, 100, 100).is_none());
    }
}
