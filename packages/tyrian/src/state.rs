use crate::{Mode, Palette, analyze_wallpaper, default_palette, sample_image};
use serde::Deserialize;
use std::env;
use std::fs::{self, File, OpenOptions};
use std::io::{self, BufReader, Write};
use std::path::{Path, PathBuf};

#[cfg(unix)]
mod refresh;

const ACTIVE_PALETTE: &str = "tyrian/active.json";

fn absolute_env(name: &str) -> Option<PathBuf> {
    env::var_os(name)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
}

fn xdg_home(name: &str, fallback: &str) -> Option<PathBuf> {
    absolute_env(name)
        .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(fallback)))
}

fn state_home() -> io::Result<PathBuf> {
    xdg_home("XDG_STATE_HOME", ".local/state")
        .ok_or_else(|| io::Error::other("HOME is unavailable"))
}

fn optional<T>(value: io::Result<T>) -> io::Result<Option<T>> {
    match value {
        Ok(value) => Ok(Some(value)),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}

pub fn read_palette(path: &Path) -> io::Result<Palette> {
    Ok(serde_json::from_reader(BufReader::new(File::open(path)?))?)
}

pub fn configured_default() -> io::Result<Palette> {
    if let Some(config) = xdg_home("XDG_CONFIG_HOME", ".config")
        && let Some(palette) = optional(read_palette(&config.join("tyrian/default.json")))?
    {
        return Ok(palette);
    }
    Ok(default_palette()?)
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

#[derive(Default, Deserialize)]
#[serde(default, rename_all = "camelCase")]
struct Config {
    follow_wallpaper: bool,
}

fn configured_follow() -> io::Result<bool> {
    if let Some(config) = xdg_home("XDG_CONFIG_HOME", ".config")
        && let Some(file) = optional(File::open(config.join("tyrian/config.json")))?
    {
        return Ok(serde_json::from_reader::<_, Config>(file)?.follow_wallpaper);
    }
    Ok(false)
}

#[cfg(unix)]
const FOLLOW: &str = "following.json";
#[cfg(unix)]
const PIN: &str = "pinned.json";

// The pointer commits the choice and its palette together. active.json always
// reads as an ordinary palette, including for clients from earlier releases.
#[cfg(unix)]
fn preference(state: &Path) -> io::Result<Option<bool>> {
    match fs::read_link(state.join(ACTIVE_PALETTE)) {
        Ok(target) if target == Path::new(FOLLOW) => Ok(Some(true)),
        Ok(target) if target == Path::new(PIN) => Ok(Some(false)),
        Ok(_) => Ok(None),
        Err(e)
            if matches!(
                e.kind(),
                io::ErrorKind::NotFound | io::ErrorKind::InvalidInput
            ) =>
        {
            Ok(None)
        }
        Err(e) => Err(e),
    }
}

#[cfg(not(unix))]
fn preference(state: &Path) -> io::Result<Option<bool>> {
    optional(File::open(state.join("tyrian/follow-wallpaper.json")))?
        .map(|file| serde_json::from_reader(file).map_err(io::Error::from))
        .transpose()
}

pub fn follows_wallpaper() -> io::Result<bool> {
    match preference(&state_home()?)? {
        Some(value) => Ok(value),
        None => configured_follow(),
    }
}

// All writers hold the selection lock. A leftover staging file belongs to a
// previous, interrupted transaction.
fn write_json(path: &Path, value: &impl serde::Serialize) -> io::Result<()> {
    let temp = path.with_extension("tmp");
    optional(fs::remove_file(&temp))?;
    let mut file = OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&temp)?;
    serde_json::to_writer_pretty(&mut file, value)?;
    writeln!(file)?;
    file.sync_all()?;
    fs::rename(temp, path)
}

#[cfg(unix)]
fn write_active(state: &Path, palette: &Palette, follow: Option<bool>) -> io::Result<()> {
    let active = state.join(ACTIVE_PALETTE);
    let dir = active.parent().unwrap();
    let target = follow.map(|value| if value { FOLLOW } else { PIN });
    write_json(
        &target.map_or_else(|| active.clone(), |name| dir.join(name)),
        palette,
    )?;
    if let Some(name) = target
        && fs::read_link(&active).ok().as_deref() != Some(Path::new(name))
    {
        let pointer = dir.join(".selection.tmp");
        optional(fs::remove_file(&pointer))?;
        std::os::unix::fs::symlink(name, &pointer)?;
        fs::rename(pointer, active)?;
    }
    Ok(())
}

#[cfg(not(unix))]
fn write_active(state: &Path, palette: &Palette, follow: Option<bool>) -> io::Result<()> {
    write_json(&state.join(ACTIVE_PALETTE), palette)?;
    let policy = state.join("tyrian/follow-wallpaper.json");
    match follow {
        Some(value) => write_json(&policy, &value),
        None => optional(fs::remove_file(policy)).map(|_| ()),
    }
}

fn update(operation: impl FnOnce(&Path) -> io::Result<bool>) -> io::Result<()> {
    let state = state_home()?;
    let dir = state.join("tyrian");
    fs::create_dir_all(&dir)?;
    let lock = OpenOptions::new()
        .create(true)
        .truncate(false)
        .read(true)
        .write(true)
        .open(dir.join("selection.lock"))?;
    lock.lock()?;
    let changed = operation(&state)?;
    drop(lock);
    // Hooks are free to call Tyrian. Each consumer reads the latest committed selection.
    if changed {
        #[cfg(unix)]
        refresh::clients(&state)?;
    }
    Ok(())
}

fn commit(state: &Path, palette: &Palette, follow: Option<bool>) -> io::Result<bool> {
    write_active(state, palette, follow)?;
    Ok(true)
}

/// An explicit selection pins the palette until the user resumes following.
pub fn activate(palette: &Palette) -> io::Result<()> {
    update(|state| commit(state, palette, Some(false)))
}

fn current_wallpaper(state: &Path) -> io::Result<Option<PathBuf>> {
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
    let pixels =
        sample_image(sample).map_err(|e| io::Error::other(format!("{}: {e}", sample.display())))?;
    let mut palette = analyze_wallpaper(&pixels, mode).palette;
    palette.name = path
        .file_stem()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned();
    Ok(palette)
}

fn selected_palette(state: &Path, follow: bool, mode: Option<Mode>) -> io::Result<Palette> {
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

/// None restores the declarative policy. Enabling immediately uses the displayed wallpaper.
pub fn set_follow_wallpaper(choice: Option<bool>, mode: Option<Mode>) -> io::Result<()> {
    update(|state| {
        let follow = match choice {
            Some(value) => value,
            None => configured_follow()?,
        };
        commit(state, &selected_palette(state, follow, mode)?, choice)
    })
}

pub fn wallpaper_changed(path: &Path, thumbnail: Option<&Path>) -> io::Result<()> {
    update(|state| {
        if !follows_wallpaper()? || current_wallpaper(state)?.as_deref() != Some(path) {
            return Ok(false);
        }
        let current_thumbnail = state.join("caelestia/wallpaper/thumbnail.jpg");
        let palette = from_wallpaper(
            path,
            thumbnail.unwrap_or(&current_thumbnail),
            current_palette()?.mode,
        )?;
        if current_wallpaper(state)?.as_deref() == Some(path) {
            return commit(state, &palette, preference(state)?);
        }
        Ok(false)
    })
}

/// Replay the saved selection (or the configured default) at session startup.
pub fn sync() -> io::Result<()> {
    update(|state| {
        if follows_wallpaper()? && current_wallpaper(state)?.is_some() {
            match selected_palette(state, true, None) {
                Ok(palette) => return commit(state, &palette, preference(state)?),
                Err(error) => eprintln!("tyrian: keeping the saved palette: {error}"),
            }
        }
        for path in [ACTIVE_PALETTE, "palette/active.json"] {
            if let Some(file) = optional(File::open(state.join(path)))? {
                let saved: serde_json::Value = serde_json::from_reader(file)?;
                let palette: Palette = serde_json::from_value(saved.clone())?;
                if path != ACTIVE_PALETTE || serde_json::to_value(&palette)? != saved {
                    return commit(state, &palette, preference(state)?);
                }
                break;
            }
        }
        Ok(true)
    })
}
