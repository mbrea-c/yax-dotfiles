//! Effects of a selection. The active file is committed under the lock. Clients run after it.

mod active;
#[cfg(unix)]
mod hooks;
#[cfg(unix)]
mod neovim;

use crate::{paths::state_home, state::selection_lock};
pub use active::UpdateActive;
use std::{io, path::Path};

pub enum Action {
    UpdateActive(UpdateActive),
    #[cfg(unix)]
    ReloadNeovim,
    #[cfg(unix)]
    ReloadKitty,
    #[cfg(unix)]
    RenderCaelestia,
    #[cfg(unix)]
    RunCustomHooks,
}

impl Action {
    fn run(self, state: &Path) -> io::Result<()> {
        match self {
            Self::UpdateActive(update) => update.write(state),
            #[cfg(unix)]
            Self::ReloadNeovim => neovim::reload(state),
            #[cfg(unix)]
            Self::ReloadKitty => hooks::run_adapter(hooks::KITTY),
            #[cfg(unix)]
            Self::RenderCaelestia => hooks::run_adapter(hooks::CAELESTIA),
            #[cfg(unix)]
            Self::RunCustomHooks => hooks::run_custom(),
        }
    }
}

pub(crate) enum ActionPlan {
    /// Commit the selection, then refresh all clients.
    Apply(UpdateActive),
    /// Replay the current palette without changing the selection.
    Refresh,
    /// A stale or disabled trigger has no effects.
    Ignore,
}

pub(crate) fn dispatch(resolve: impl FnOnce(&Path) -> io::Result<ActionPlan>) -> io::Result<()> {
    let state = state_home()?;
    {
        let _lock = selection_lock(&state)?;
        match resolve(&state)? {
            ActionPlan::Apply(update) => Action::UpdateActive(update).run(&state)?,
            ActionPlan::Refresh => {}
            ActionPlan::Ignore => return Ok(()),
        }
    }
    // Hooks may call Tyrian and must see the latest committed selection.
    #[cfg(unix)]
    {
        let mut errors = Vec::new();
        for action in [
            Action::ReloadNeovim,
            Action::ReloadKitty,
            Action::RenderCaelestia,
            Action::RunCustomHooks,
        ] {
            if let Err(error) = action.run(&state) {
                errors.push(error.to_string());
            }
        }
        if !errors.is_empty() {
            return Err(io::Error::other(format!(
                "palette saved, refresh failed: {}",
                errors.join(", ")
            )));
        }
    }
    Ok(())
}

#[cfg(unix)]
fn visit_directory(dir: &Path, visit: impl Fn(&Path) -> io::Result<()>) -> io::Result<()> {
    let Some(entries) = crate::paths::optional(std::fs::read_dir(dir))
        .map_err(|e| io::Error::other(format!("{}: {e}", dir.display())))?
    else {
        return Ok(());
    };
    let mut errors = Vec::new();
    for entry in entries {
        match entry {
            Ok(entry) => {
                if let Err(error) = visit(&entry.path()) {
                    errors.push(format!("{}: {error}", entry.path().display()));
                }
            }
            Err(error) => errors.push(format!("{}: {error}", dir.display())),
        }
    }
    if errors.is_empty() {
        Ok(())
    } else {
        Err(io::Error::other(errors.join(", ")))
    }
}
