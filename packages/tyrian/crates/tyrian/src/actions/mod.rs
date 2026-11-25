//! Commit selections and target files under the lock, then notify clients.

mod active;
#[cfg(unix)]
mod hooks;
#[cfg(unix)]
mod neovim;
mod targets;

use crate::{
    config::Config,
    paths::state_home,
    state::{current_palette, selection_lock},
};
pub use active::UpdateActive;
use std::{
    io,
    path::Path,
    process::{Command, Stdio},
};

pub enum Action {
    UpdateActive(UpdateActive),
    ReloadTarget {
        name: String,
        argv: Vec<String>,
    },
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
            Self::ReloadTarget { name, argv } => {
                let status = Command::new(&argv[0])
                    .args(&argv[1..])
                    .stdin(Stdio::null())
                    .stdout(Stdio::null())
                    .status()
                    .map_err(|e| io::Error::other(format!("target {name:?}: {}: {e}", argv[0])))?;
                if !status.success() {
                    return Err(io::Error::other(format!(
                        "target {name:?}: {}: {status}",
                        argv[0]
                    )));
                }
                Ok(())
            }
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
    Apply(UpdateActive),
    Refresh,
    Ignore,
}

#[derive(Clone, Copy, PartialEq)]
pub(crate) enum Dispatch {
    Selection,
    Sync,
    /// Home Manager activation can run before any desktop clients exist.
    TargetsOnly,
}

pub fn sync_targets() -> io::Result<()> {
    dispatch(Dispatch::TargetsOnly, |_| Ok(ActionPlan::Refresh))
}

pub(crate) fn dispatch(
    mode: Dispatch,
    resolve: impl FnOnce(&Path) -> io::Result<ActionPlan>,
) -> io::Result<()> {
    let state = state_home()?;
    let mut refresh = Vec::new();
    let mut errors = Vec::new();
    {
        let _lock = selection_lock(&state)?;
        let plan = resolve(&state)?;
        let palette = match &plan {
            ActionPlan::Apply(update) => &update.palette,
            ActionPlan::Refresh => &current_palette()?,
            ActionPlan::Ignore => return Ok(()),
        };
        let rendered = targets::prepare(Config::load()?.targets, palette)?;
        if let ActionPlan::Apply(update) = plan {
            Action::UpdateActive(update).run(&state)?;
        }
        for target in rendered {
            match target.install(mode == Dispatch::Sync) {
                Ok(action) => refresh.extend(action),
                Err(error) => errors.push(error.to_string()),
            }
        }
    }
    // A reload may call Tyrian. It always reads the latest committed files.
    #[cfg(unix)]
    if mode != Dispatch::TargetsOnly {
        refresh.extend([
            Action::ReloadNeovim,
            Action::ReloadKitty,
            Action::RenderCaelestia,
            Action::RunCustomHooks,
        ]);
    }
    for action in refresh {
        if let Err(error) = action.run(&state) {
            errors.push(error.to_string());
        }
    }
    if !errors.is_empty() {
        let context = if mode == Dispatch::Selection {
            "palette saved, refresh failed"
        } else {
            "sync failed"
        };
        return Err(io::Error::other(format!(
            "{context}: {}",
            errors.join(", ")
        )));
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
