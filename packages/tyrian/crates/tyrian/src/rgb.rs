use bevy_color::{ColorToPacked, LinearRgba, Luminance, Oklaba, Oklcha, Srgba};
use serde::{Deserialize, Serialize};

/// An opaque sRGB color quantized to the bytes stored in palette files.
#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(try_from = "String", into = "String")]
pub struct QuantizedRgb(pub u8, pub u8, pub u8);

impl TryFrom<String> for QuantizedRgb {
    type Error = String;

    fn try_from(value: String) -> Result<Self, Self::Error> {
        let hex = value.strip_prefix('#').unwrap_or(&value);
        let invalid = || format!("expected a six-digit RGB color, got {value:?}");
        if hex.len() != 6 || !hex.bytes().all(|byte| byte.is_ascii_hexdigit()) {
            return Err(invalid());
        }
        Srgba::hex(hex).map(Self::from_srgba).map_err(|_| invalid())
    }
}

impl From<QuantizedRgb> for String {
    fn from(QuantizedRgb(red, green, blue): QuantizedRgb) -> Self {
        format!("#{red:02x}{green:02x}{blue:02x}")
    }
}

impl From<QuantizedRgb> for Srgba {
    fn from(QuantizedRgb(r, g, b): QuantizedRgb) -> Self {
        Self::rgb_u8(r, g, b)
    }
}

impl From<QuantizedRgb> for Oklaba {
    fn from(rgb: QuantizedRgb) -> Self {
        Srgba::from(rgb).into()
    }
}

impl From<QuantizedRgb> for Oklcha {
    fn from(rgb: QuantizedRgb) -> Self {
        Srgba::from(rgb).into()
    }
}

impl QuantizedRgb {
    pub const BLACK: Self = Self(0, 0, 0);
    pub const WHITE: Self = Self(255, 255, 255);

    fn from_srgba(color: Srgba) -> Self {
        let [r, g, b] = color.to_u8_array_no_alpha();
        Self(r, g, b)
    }

    /// Keep the requested OKLCH lightness and hue when a shade needs less chroma to fit sRGB.
    pub(crate) fn from_oklch_gamut_mapped(color: Oklcha) -> Self {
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
        Self::from_srgba(linear.into())
    }

    pub fn mix(self, other: Self, fraction: f64) -> Self {
        // Interpolate the byte values so half steps round consistently in exported themes.
        let channel =
            |a: u8, b: u8| (f64::from(a) + (f64::from(b) - f64::from(a)) * fraction).round() as u8;
        Self(
            channel(self.0, other.0),
            channel(self.1, other.1),
            channel(self.2, other.2),
        )
    }

    fn luminance(self) -> f64 {
        f64::from(Srgba::from(self).luminance())
    }

    pub fn contrast(self, other: Self) -> f64 {
        let (a, b) = (self.luminance(), other.luminance());
        (a.max(b) + 0.05) / (a.min(b) + 0.05)
    }

    pub fn readable_on(self, background: Self, toward: Self, ratio: f64) -> Self {
        if self.contrast(background) >= ratio {
            return self;
        }
        let (mut low, mut high) = (0.0, 1.0);
        for _ in 0..12 {
            let mid = (low + high) / 2.0;
            if self.mix(toward, mid).contrast(background) >= ratio {
                high = mid;
            } else {
                low = mid;
            }
        }
        self.mix(toward, high)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn palette_colors_use_opaque_six_digit_hex() {
        for input in ["#ABCdEF", "ABCdEF"] {
            let rgb: QuantizedRgb = serde_json::from_value(input.into()).unwrap();
            assert_eq!(rgb, QuantizedRgb(0xab, 0xcd, 0xef));
            assert_eq!(serde_json::to_value(rgb).unwrap(), "#abcdef");
        }
        for input in ["#abc", "#abcd", "#abcdef80", "+abcde", "xyzxyz"] {
            assert!(QuantizedRgb::try_from(input.to_owned()).is_err());
        }
    }

    #[test]
    fn gamut_mapping_preserves_primaries_and_reduces_out_of_gamut_chroma() {
        for color in [
            QuantizedRgb::BLACK,
            QuantizedRgb::WHITE,
            QuantizedRgb(255, 0, 0),
            QuantizedRgb(0, 255, 0),
            QuantizedRgb(0, 0, 255),
        ] {
            assert_eq!(QuantizedRgb::from_oklch_gamut_mapped(color.into()), color);
        }
        let target = Oklcha::lch(0.65, 0.38, 45.0);
        let encoded = Oklcha::from(QuantizedRgb::from_oklch_gamut_mapped(target));
        assert!(encoded.chroma < target.chroma);
        assert!((encoded.lightness - target.lightness).abs() < 0.002);
        assert!((encoded.hue - target.hue).abs() < 1.0);
    }

    #[test]
    fn mixed_export_colors_round_half_channels_up() {
        assert_eq!(
            QuantizedRgb(190, 115, 77).mix(QuantizedRgb(21, 25, 32), 0.1),
            QuantizedRgb(173, 106, 73)
        );
    }
}
