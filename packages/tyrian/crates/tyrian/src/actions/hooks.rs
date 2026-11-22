use super::visit_directory;
use crate::paths::{config_dir, optional};
use std::fs;
use std::io;
use std::os::unix::fs::PermissionsExt;
use std::path::Path;
use std::process::{Command, Stdio};

pub(super) const KITTY: &str = "kitty";
pub(super) const CAELESTIA: &str = "caelestia";

pub(super) fn run_adapter(name: &str) -> io::Result<()> {
    if let Some(config) = config_dir() {
        let path = config.join("after-publish.d").join(name);
        if optional(path.symlink_metadata())?.is_some() {
            run(&path).map_err(|e| io::Error::other(format!("{}: {e}", path.display())))?;
        }
    }
    Ok(())
}

pub(super) fn run_custom() -> io::Result<()> {
    let Some(config) = config_dir() else {
        return Ok(());
    };
    visit_directory(&config.join("after-publish.d"), |path| {
        match path.file_name().and_then(|name| name.to_str()) {
            Some(KITTY | CAELESTIA) => Ok(()),
            _ => run(path),
        }
    })
}

fn run(path: &Path) -> io::Result<()> {
    let metadata = fs::metadata(path)?;
    if !metadata.is_file() || metadata.permissions().mode() & 0o111 == 0 {
        return Ok(());
    }
    let status = Command::new(path)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .status()?;
    if status.success() {
        Ok(())
    } else {
        Err(io::Error::other(status.to_string()))
    }
}
