//! Inputs that can select a new palette and the policy for accepting them.

mod wallpaper;

use crate::actions::{self, ActionPlan, Dispatch, UpdateActive};
use crate::state::{FollowPolicy, preference, upgrade_saved};
use crate::{Mode, Palette};
use std::io;
pub use wallpaper::Wallpaper;

/// A wallpaper notification carries its source image. An explicit scheme carries its resolved colors.
pub enum Trigger {
    Wallpaper(Wallpaper),
    Scheme(Palette),
}

impl Trigger {
    pub fn dispatch(self) -> io::Result<()> {
        actions::dispatch(Dispatch::Selection, |state| match self {
            Self::Wallpaper(wallpaper) => wallpaper.resolve(state),
            Self::Scheme(palette) => Ok(ActionPlan::Apply(UpdateActive {
                palette,
                policy: FollowPolicy::Pinned,
            })),
        })
    }
}

/// Enabling follow mode immediately samples the displayed wallpaper. None restores configuration.
pub fn set_follow_wallpaper(choice: Option<bool>, mode: Option<Mode>) -> io::Result<()> {
    actions::dispatch(Dispatch::Selection, |state| {
        let policy = FollowPolicy::from(choice);
        let palette = wallpaper::selected_palette(state, policy.follows_wallpaper()?, mode)?;
        Ok(ActionPlan::Apply(UpdateActive { palette, policy }))
    })
}

/// Restore the current selection and replay its client actions on session startup.
pub fn sync() -> io::Result<()> {
    actions::dispatch(Dispatch::Sync, |state| {
        let policy = preference(state)?;
        if policy.follows_wallpaper()? && wallpaper::current_wallpaper(state)?.is_some() {
            match wallpaper::selected_palette(state, true, None) {
                Ok(palette) => return Ok(ActionPlan::Apply(UpdateActive { palette, policy })),
                Err(error) => eprintln!("tyrian: keeping the saved palette: {error}"),
            }
        }
        Ok(match upgrade_saved(state)? {
            Some(palette) => ActionPlan::Apply(UpdateActive { palette, policy }),
            None => ActionPlan::Refresh,
        })
    })
}
