use clap::{Parser, Subcommand};
use std::path::PathBuf;
use tyrian::AnchorLimits;

/// Generate, select, and export desktop and terminal color palettes.
#[derive(Parser)]
#[command(name = "tyrian", version)]
pub enum Cli {
    /// Print the configured default palette.
    Default,

    /// List built-in and configured palette names.
    Schemes,

    /// Select a named palette and refresh clients.
    Select { name: String },

    /// Generate a palette from an image.
    #[command(args_override_self = true)]
    Wallpaper {
        image: PathBuf,

        /// Generate a light palette.
        #[arg(long)]
        light: bool,

        /// Override the ANSI anchor limits (hue, chroma, lightness).
        #[arg(long, value_name = "H,C,L")]
        ansi: Option<AnchorLimits>,

        /// Override the background anchor limits (hue, chroma, lightness).
        #[arg(long, value_name = "H,C,L")]
        background: Option<AnchorLimits>,

        /// Override the foreground anchor limits (hue, chroma, lightness).
        #[arg(long, value_name = "H,C,L")]
        foreground: Option<AnchorLimits>,
    },

    /// Export a palette in Caelestia's format. Uses the current palette by default.
    Caelestia { palette: Option<PathBuf> },

    /// Activate a palette from a JSON file. Use - to read from standard input.
    Publish { palette: PathBuf },

    /// Show or change whether Tyrian follows Caelestia's wallpaper.
    FollowWallpaper {
        #[command(subcommand)]
        action: Option<FollowAction>,
    },

    /// Handle a desktop event.
    Event {
        #[command(subcommand)]
        event: Event,
    },

    /// Reapply the active palette to desktop clients.
    Sync {
        /// Install configured target files and notify only targets whose contents changed.
        #[arg(long)]
        targets_only: bool,
    },

    /// Print the active palette.
    Current {
        // Accepted for clients that requested editor surfaces separately.
        #[arg(long = "editor", hide = true)]
        _editor: bool,
    },

    /// Export the active palette as a Kitty color configuration.
    Kitty,
}

#[derive(Subcommand)]
pub enum FollowAction {
    /// Follow the current wallpaper and subsequent changes.
    On {
        /// Generate light palettes.
        #[arg(long, conflicts_with = "dark")]
        light: bool,

        /// Generate dark palettes.
        #[arg(long)]
        dark: bool,
    },
    /// Pin the current palette.
    Off,
    /// Use the followWallpaper setting from the configuration file.
    Config,
}

#[derive(Subcommand)]
pub enum Event {
    /// Select a scheme from a JSON file. Use - to read from standard input.
    Scheme { palette: PathBuf },
    /// Update the palette when the wallpaper changes.
    Wallpaper {
        image: PathBuf,
        thumbnail: Option<PathBuf>,
    },
}
