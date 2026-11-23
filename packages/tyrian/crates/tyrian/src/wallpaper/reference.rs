//! Authored reference shades for the editor and terminal. ANSI slot order is significant.

use crate::{Mode, QuantizedRgb as Rgb};

#[derive(Clone, Copy)]
pub(super) struct Family {
    pub name: &'static str,
    pub dark: Rgb,
    pub light: Rgb,
}

impl Family {
    pub(super) fn anchor(self, mode: Mode) -> Rgb {
        match mode {
            Mode::Dark => self.dark,
            Mode::Light => self.light,
        }
    }
}

// Red is vivid, yellow is lighter, and blue and cyan are quieter. Keep distinct
// hue families in both modes while giving each a deliberate tone and chroma.
pub(super) const FAMILIES: [Family; 6] = [
    Family {
        name: "Red",
        dark: Rgb(231, 124, 110),
        light: Rgb(160, 66, 55),
    },
    Family {
        name: "Green",
        dark: Rgb(151, 183, 117),
        light: Rgb(71, 99, 38),
    },
    Family {
        name: "Yellow",
        dark: Rgb(213, 175, 102),
        light: Rgb(133, 96, 30),
    },
    Family {
        name: "Blue",
        dark: Rgb(136, 174, 216),
        light: Rgb(54, 95, 146),
    },
    Family {
        name: "Magenta",
        dark: Rgb(194, 138, 181),
        light: Rgb(129, 62, 118),
    },
    Family {
        name: "Cyan",
        dark: Rgb(117, 183, 176),
        light: Rgb(43, 103, 98),
    },
];

pub(super) const REFERENCE_ACCENT: usize = 3;
pub(super) const MUTED_CONTRAST: f64 = 3.5;

pub(super) struct Surfaces {
    pub background: Rgb,
    pub foreground: Rgb,
    pub ink: Rgb,
}

pub(super) fn surfaces(mode: Mode) -> Surfaces {
    match mode {
        Mode::Dark => Surfaces {
            background: Rgb(16, 18, 25),
            foreground: Rgb(182, 181, 173),
            ink: Rgb::WHITE,
        },
        Mode::Light => Surfaces {
            background: Rgb(249, 246, 238),
            foreground: Rgb(65, 64, 72),
            ink: Rgb::BLACK,
        },
    }
}
