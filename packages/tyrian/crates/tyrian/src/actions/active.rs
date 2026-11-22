#[cfg(unix)]
use crate::state::{FOLLOW, PIN};
use crate::{
    Palette,
    paths::optional,
    state::{ACTIVE_PALETTE, FollowPolicy},
};
use std::fs::{self, OpenOptions};
use std::io::{self, Write};
use std::path::Path;

/// Commit the palette and its follow preference as one selection.
pub struct UpdateActive {
    pub palette: Palette,
    pub policy: FollowPolicy,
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

impl UpdateActive {
    #[cfg(unix)]
    pub(super) fn write(self, state: &Path) -> io::Result<()> {
        let active = state.join(ACTIVE_PALETTE);
        let dir = active.parent().unwrap();
        let target = match self.policy {
            FollowPolicy::FollowWallpaper => Some(FOLLOW),
            FollowPolicy::Pinned => Some(PIN),
            FollowPolicy::Configured => None,
        };
        write_json(
            &target.map_or_else(|| active.clone(), |name| dir.join(name)),
            &self.palette,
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
    pub(super) fn write(self, state: &Path) -> io::Result<()> {
        write_json(&state.join(ACTIVE_PALETTE), &self.palette)?;
        let policy = state.join("tyrian/follow-wallpaper.json");
        match self.policy {
            FollowPolicy::FollowWallpaper => write_json(&policy, &true),
            FollowPolicy::Pinned => write_json(&policy, &false),
            FollowPolicy::Configured => optional(fs::remove_file(policy)).map(|_| ()),
        }
    }
}
