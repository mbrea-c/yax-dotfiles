use crate::actions::{ActionPlan, UpdateActive};
use crate::paths::optional;
use crate::state::{current_palette, preference};
use crate::{Mode, Palette, analyze_wallpaper_tuned, config::Config, sample_image};
use std::{
    fs, io,
    path::{Path, PathBuf},
};

/// A Caelestia wallpaper notification. Video wallpapers may supply a still thumbnail.
pub struct Wallpaper {
    pub image: PathBuf,
    pub thumbnail: Option<PathBuf>,
}

impl Wallpaper {
    pub(super) fn resolve(self, state: &Path) -> io::Result<ActionPlan> {
        let policy = preference(state)?;
        if !policy.follows_wallpaper()? || current_wallpaper(state)?.as_deref() != Some(&self.image)
        {
            return Ok(ActionPlan::Ignore);
        }
        let thumbnail = self
            .thumbnail
            .unwrap_or_else(|| state.join("caelestia/wallpaper/thumbnail.jpg"));
        let palette = from_wallpaper(&self.image, &thumbnail, current_palette()?.mode)?;
        // Caelestia can replace the wallpaper while ImageMagick is sampling.
        if current_wallpaper(state)?.as_deref() != Some(&self.image) {
            return Ok(ActionPlan::Ignore);
        }
        Ok(ActionPlan::Apply(UpdateActive { palette, policy }))
    }
}

pub(super) fn current_wallpaper(state: &Path) -> io::Result<Option<PathBuf>> {
    Ok(optional(fs::read_to_string(
        state.join("caelestia/wallpaper/path.txt"),
    ))?
    .filter(|s| !s.is_empty())
    .map(PathBuf::from))
}

fn from_wallpaper(path: &Path, thumbnail: &Path, mode: Mode) -> io::Result<Palette> {
    let ext = path
        .extension()
        .and_then(|s| s.to_str())
        .unwrap_or_default()
        .to_ascii_lowercase();
    let sample =
        if matches!(ext.as_str(), "mp4" | "mkv" | "webm" | "mov" | "avi") || !path.is_file() {
            thumbnail
        } else {
            path
        };
    let limits = Config::load()?.palette_limits;
    let pixels =
        sample_image(sample).map_err(|e| io::Error::other(format!("{}: {e}", sample.display())))?;
    let mut palette = analyze_wallpaper_tuned(&pixels, mode, limits).palette;
    palette.name = path
        .file_stem()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned();
    Ok(palette)
}

pub(super) fn selected_palette(
    state: &Path,
    follow: bool,
    mode: Option<Mode>,
) -> io::Result<Palette> {
    let current = current_palette()?;
    let thumbnail = state.join("caelestia/wallpaper/thumbnail.jpg");
    if follow
        && let Some(path) = current_wallpaper(state)?
        && (path.is_file() || thumbnail.is_file())
    {
        return from_wallpaper(&path, &thumbnail, mode.unwrap_or(current.mode));
    }
    if follow && mode.is_some() {
        return Err(io::Error::new(
            io::ErrorKind::NotFound,
            "select a wallpaper before changing its light or dark mode",
        ));
    }
    Ok(current)
}
