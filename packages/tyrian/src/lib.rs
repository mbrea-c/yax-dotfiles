mod color;
mod desktop;
mod oklab;
mod palette;
mod state;
mod wallpaper;

pub use color::Rgb;
pub use palette::{Mode, Palette};
pub use state::{
    activate, configured_default, current_palette, follows_wallpaper, read_palette,
    set_follow_wallpaper, sync, wallpaper_changed,
};
pub use wallpaper::{
    PaletteLimits, SAMPLE_BYTES, SAMPLE_SIDE, Tuning, WallpaperAnalysis, analyze_seed,
    analyze_seed_tuned, analyze_wallpaper, analyze_wallpaper_tuned,
};

use std::{
    error::Error,
    fs::File,
    path::Path,
    process::{Command, Stdio},
};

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

pub fn default_palette() -> Result<Palette, serde_json::Error> {
    serde_json::from_str(include_str!("../gruvbox.json"))
}
