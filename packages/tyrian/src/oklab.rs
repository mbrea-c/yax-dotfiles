use crate::Rgb;
use bevy_color::{LinearRgba, Oklcha};

// Keep the requested OKLCH lightness and hue when a shade needs less chroma to fit sRGB.
pub(crate) fn shade(color: Oklcha) -> Rgb {
    let in_gamut = |linear: LinearRgba| {
        // Converting an sRGB primary through f32 matrices can leave it a few ulps outside.
        [linear.red, linear.green, linear.blue]
            .into_iter()
            .all(|channel| (-1e-6..=1.0 + 1e-6).contains(&channel))
    };
    let mut linear = LinearRgba::from(color);
    if !in_gamut(linear) {
        let (mut low, mut high) = (0.0, color.chroma);
        for _ in 0..12 {
            let mid = (low + high) / 2.0;
            if in_gamut(color.with_chroma(mid).into()) {
                low = mid;
            } else {
                high = mid;
            }
        }
        linear = color.with_chroma(low).into();
    }
    Rgb::from_srgba(linear.into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn gamut_mapping_preserves_primaries_and_reduces_out_of_gamut_chroma() {
        for color in [
            Rgb::BLACK,
            Rgb::WHITE,
            Rgb(255, 0, 0),
            Rgb(0, 255, 0),
            Rgb(0, 0, 255),
        ] {
            assert_eq!(shade(color.into()), color);
        }
        let target = Oklcha::lch(0.65, 0.38, 45.0);
        let encoded = Oklcha::from(shade(target));
        assert!(encoded.chroma < target.chroma);
        assert!((encoded.lightness - target.lightness).abs() < 0.002);
        assert!((encoded.hue - target.hue).abs() < 1.0);
    }
}
