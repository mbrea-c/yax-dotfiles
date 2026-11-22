use bevy_color::{ColorToPacked, Luminance, Oklaba, Oklcha, Srgba};
use serde::{Deserialize, Serialize};

/// An opaque sRGB color quantized to the bytes stored in palette files.
#[derive(Clone, Copy, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(try_from = "String", into = "String")]
pub struct Rgb(pub u8, pub u8, pub u8);

impl TryFrom<String> for Rgb {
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

impl From<Rgb> for String {
    fn from(Rgb(red, green, blue): Rgb) -> Self {
        format!("#{red:02x}{green:02x}{blue:02x}")
    }
}

impl From<Rgb> for Srgba {
    fn from(Rgb(r, g, b): Rgb) -> Self {
        Self::rgb_u8(r, g, b)
    }
}

impl From<Rgb> for Oklaba {
    fn from(rgb: Rgb) -> Self {
        Srgba::from(rgb).into()
    }
}

impl From<Rgb> for Oklcha {
    fn from(rgb: Rgb) -> Self {
        Srgba::from(rgb).into()
    }
}

impl Rgb {
    pub const BLACK: Self = Self(0, 0, 0);
    pub const WHITE: Self = Self(255, 255, 255);

    pub(crate) fn from_srgba(color: Srgba) -> Self {
        let [r, g, b] = color.to_u8_array_no_alpha();
        Self(r, g, b)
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
            let rgb: Rgb = serde_json::from_value(input.into()).unwrap();
            assert_eq!(rgb, Rgb(0xab, 0xcd, 0xef));
            assert_eq!(serde_json::to_value(rgb).unwrap(), "#abcdef");
        }
        for input in ["#abc", "#abcd", "#abcdef80", "+abcde", "xyzxyz"] {
            assert!(Rgb::try_from(input.to_owned()).is_err());
        }
    }

    #[test]
    fn mixed_export_colors_round_half_channels_up() {
        assert_eq!(
            Rgb(190, 115, 77).mix(Rgb(21, 25, 32), 0.1),
            Rgb(173, 106, 73)
        );
    }
}
