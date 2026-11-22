use crate::config::{Config, configured_default};
use crate::paths::{optional, state_home};
use crate::{Palette, read_palette};
use std::fs::{self, File, OpenOptions};
use std::{io, path::Path};

pub(crate) const ACTIVE_PALETTE: &str = "tyrian/active.json";
#[cfg(unix)]
pub(crate) const FOLLOW: &str = "following.json";
#[cfg(unix)]
pub(crate) const PIN: &str = "pinned.json";

/// The preference stored with the active palette.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum FollowPolicy {
    Configured,
    FollowWallpaper,
    Pinned,
}

impl From<Option<bool>> for FollowPolicy {
    fn from(choice: Option<bool>) -> Self {
        match choice {
            Some(true) => Self::FollowWallpaper,
            Some(false) => Self::Pinned,
            None => Self::Configured,
        }
    }
}

impl FollowPolicy {
    pub(crate) fn follows_wallpaper(self) -> io::Result<bool> {
        match self {
            Self::FollowWallpaper => Ok(true),
            Self::Pinned => Ok(false),
            Self::Configured => Ok(Config::load()?.follow_wallpaper),
        }
    }
}

pub fn current_palette() -> io::Result<Palette> {
    let state = state_home()?;
    for path in [ACTIVE_PALETTE, "palette/active.json"] {
        if let Some(palette) = optional(read_palette(&state.join(path)))? {
            return Ok(palette);
        }
    }
    configured_default()
}

// The pointer commits the choice and its palette together. active.json always
// reads as an ordinary palette, including for clients from earlier releases.
#[cfg(unix)]
pub(crate) fn preference(state: &Path) -> io::Result<FollowPolicy> {
    match fs::read_link(state.join(ACTIVE_PALETTE)) {
        Ok(target) if target == Path::new(FOLLOW) => Ok(FollowPolicy::FollowWallpaper),
        Ok(target) if target == Path::new(PIN) => Ok(FollowPolicy::Pinned),
        Ok(_) => Ok(FollowPolicy::Configured),
        Err(e)
            if matches!(
                e.kind(),
                io::ErrorKind::NotFound | io::ErrorKind::InvalidInput
            ) =>
        {
            Ok(FollowPolicy::Configured)
        }
        Err(e) => Err(e),
    }
}

#[cfg(not(unix))]
pub(crate) fn preference(state: &Path) -> io::Result<FollowPolicy> {
    optional(File::open(state.join("tyrian/follow-wallpaper.json")))?
        .map(|file| serde_json::from_reader::<_, bool>(file).map_err(io::Error::from))
        .transpose()
        .map(FollowPolicy::from)
}

pub fn follows_wallpaper() -> io::Result<bool> {
    preference(&state_home()?)?.follows_wallpaper()
}

pub(crate) fn selection_lock(state: &Path) -> io::Result<File> {
    let dir = state.join("tyrian");
    fs::create_dir_all(&dir)?;
    let lock = OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(dir.join("selection.lock"))?;
    lock.lock()?;
    Ok(lock)
}

/// Return the upgraded contents only when the saved palette needs rewriting.
pub(crate) fn upgrade_saved(state: &Path) -> io::Result<Option<Palette>> {
    for path in [ACTIVE_PALETTE, "palette/active.json"] {
        if let Some(file) = optional(File::open(state.join(path)))? {
            let saved: serde_json::Value = serde_json::from_reader(file)?;
            let palette: Palette = serde_json::from_value(saved.clone())?;
            if path != ACTIVE_PALETTE || serde_json::to_value(&palette)? != saved {
                return Ok(Some(palette));
            }
            break;
        }
    }
    Ok(None)
}
