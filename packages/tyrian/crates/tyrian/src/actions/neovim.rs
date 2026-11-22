use super::visit_directory;
use crate::paths::absolute_env;
use std::fs;
use std::io::{self, Write};
use std::os::unix::net::UnixStream;
use std::path::Path;
use std::time::Duration;

pub(super) fn reload(state: &Path) -> io::Result<()> {
    let runtime = absolute_env("XDG_RUNTIME_DIR").unwrap_or_else(|| state.to_owned());
    visit_directory(&runtime.join("tyrian/nvim"), reload_instance)
}

fn reload_instance(registration: &Path) -> io::Result<()> {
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
