use super::{absolute_env, xdg_home};
use std::fs;
use std::io::{self, Write};
use std::os::unix::{fs::PermissionsExt, net::UnixStream};
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::Duration;

fn for_each(dir: &Path, errors: &mut Vec<String>, action: impl Fn(&Path) -> io::Result<()>) {
    let entries = match fs::read_dir(dir) {
        Ok(entries) => entries,
        Err(e) if e.kind() == io::ErrorKind::NotFound => return,
        Err(e) => {
            errors.push(format!("{}: {e}", dir.display()));
            return;
        }
    };
    for entry in entries {
        match entry {
            Ok(entry) => {
                if let Err(e) = action(&entry.path()) {
                    errors.push(format!("{}: {e}", entry.path().display()));
                }
            }
            Err(e) => errors.push(format!("{}: {e}", dir.display())),
        }
    }
}

fn reload_neovim(registration: &Path) -> io::Result<()> {
    if !registration.is_symlink() {
        return Ok(());
    }
    let address = match fs::read_link(registration) {
        Ok(address) => address,
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(()),
        Err(e) => return Err(e),
    };
    let mut socket = match UnixStream::connect(address) {
        Ok(socket) => socket,
        Err(e)
            if matches!(
                e.kind(),
                io::ErrorKind::NotFound | io::ErrorKind::ConnectionRefused
            ) =>
        {
            // Each registration has a unique name. The editor may have exited uncleanly.
            return match fs::remove_file(registration) {
                Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(()),
                result => result,
            };
        }
        Err(e) => return Err(e),
    };
    // Native Neovim MessagePack-RPC notification, also works for GUI instances.
    let message = rmp_serde::to_vec(&(2, "nvim_command", ["colorscheme tyrian"]))
        .map_err(io::Error::other)?;
    socket.set_write_timeout(Some(Duration::from_secs(1)))?;
    socket.write_all(&message)
}

fn run_hook(path: &Path) -> io::Result<()> {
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

pub(super) fn clients(state: &Path) -> io::Result<()> {
    let runtime = absolute_env("XDG_RUNTIME_DIR").unwrap_or_else(|| state.to_owned());
    let mut errors = Vec::new();
    for_each(&runtime.join("tyrian/nvim"), &mut errors, reload_neovim);
    if let Some(config) = xdg_home("XDG_CONFIG_HOME", ".config") {
        for_each(
            &config.join("tyrian/after-publish.d"),
            &mut errors,
            run_hook,
        );
    }
    if errors.is_empty() {
        Ok(())
    } else {
        Err(io::Error::other(format!(
            "palette saved, refresh failed: {}",
            errors.join(", ")
        )))
    }
}
