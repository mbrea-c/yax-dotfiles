use std::{env, io, path::PathBuf};

pub(crate) fn absolute_env(name: &str) -> Option<PathBuf> {
    env::var_os(name)
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
}

fn xdg_home(name: &str, fallback: &str) -> Option<PathBuf> {
    absolute_env(name)
        .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(fallback)))
}

pub(crate) fn config_dir() -> Option<PathBuf> {
    xdg_home("XDG_CONFIG_HOME", ".config").map(|dir| dir.join("tyrian"))
}

pub(crate) fn state_home() -> io::Result<PathBuf> {
    xdg_home("XDG_STATE_HOME", ".local/state")
        .ok_or_else(|| io::Error::other("HOME is unavailable"))
}

pub(crate) fn optional<T>(value: io::Result<T>) -> io::Result<Option<T>> {
    match value {
        Ok(value) => Ok(Some(value)),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}
