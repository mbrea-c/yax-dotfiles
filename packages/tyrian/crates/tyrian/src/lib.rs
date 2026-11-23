pub mod actions;
pub mod config;
mod desktop;
mod palette;
mod paths;
mod rgb;
mod state;
pub mod triggers;
mod wallpaper;

pub use config::{AnchorLimits, PaletteLimits, configured_default};
pub use palette::{EditorColors, Mode, Palette, default_palette, read_palette};
pub use rgb::QuantizedRgb;
#[deprecated(note = "use QuantizedRgb")]
pub use rgb::QuantizedRgb as Rgb;
pub use state::{FollowPolicy, current_palette, follows_wallpaper};
pub use triggers::{Trigger, set_follow_wallpaper, sync};
pub use wallpaper::{
    SAMPLE_BYTES, SAMPLE_SIDE, WallpaperAnalysis, analyze_seed, analyze_seed_tuned,
    analyze_wallpaper, analyze_wallpaper_tuned, sample_image,
};
