mod cli;

use clap::Parser;
use cli::{Cli, Event, FollowAction};
use std::error::Error;
use std::io::{self, Write};
use std::path::Path;
use tyrian::{
    Mode, PaletteLimits, Trigger, analyze_wallpaper_tuned, config::Config, configured_default,
    current_palette, follows_wallpaper, read_palette, sample_image, set_follow_wallpaper, sync,
    triggers::Wallpaper,
};

fn print_json(value: &impl serde::Serialize) -> Result<(), Box<dyn Error>> {
    let mut stdout = io::stdout().lock();
    serde_json::to_writer_pretty(&mut stdout, value)?;
    writeln!(stdout)?;
    Ok(())
}

fn run(command: Cli) -> Result<(), Box<dyn Error>> {
    match command {
        Cli::Default => print_json(&configured_default()?),
        Cli::Schemes => {
            for name in Config::load()?.scheme_names() {
                println!("{name}");
            }
            Ok(())
        }
        Cli::Select { name } => {
            let palette = Config::load()?.resolve_scheme(&name)?;
            Ok(Trigger::Scheme(palette).dispatch()?)
        }
        Cli::Wallpaper {
            image,
            light,
            ansi,
            background,
            foreground,
        } => {
            let defaults = Config::load()?.palette_limits;
            let limits = PaletteLimits {
                ansi: ansi.unwrap_or(defaults.ansi),
                background: background.unwrap_or(defaults.background),
                foreground: foreground.unwrap_or(defaults.foreground),
            };
            let mode = if light { Mode::Light } else { Mode::Dark };
            print_json(&analyze_wallpaper_tuned(&sample_image(&image)?, mode, limits).palette)
        }
        Cli::Caelestia { palette } => {
            let palette = match palette {
                Some(path) => read_palette(&path)?,
                None => current_palette()?,
            };
            print_json(&palette.caelestia())
        }
        Cli::Publish { palette }
        | Cli::Event {
            event: Event::Scheme { palette },
        } => {
            let palette = if palette == Path::new("-") {
                serde_json::from_reader(io::stdin().lock())?
            } else {
                read_palette(&palette)?
            };
            Ok(Trigger::Scheme(palette).dispatch()?)
        }
        Cli::FollowWallpaper { action } => {
            let (choice, mode) = match action {
                None => return print_json(&follows_wallpaper()?),
                Some(FollowAction::On { light, dark }) => {
                    let mode = if light {
                        Some(Mode::Light)
                    } else if dark {
                        Some(Mode::Dark)
                    } else {
                        None
                    };
                    (Some(true), mode)
                }
                Some(FollowAction::Off) => (Some(false), None),
                Some(FollowAction::Config) => (None, None),
            };
            Ok(set_follow_wallpaper(choice, mode)?)
        }
        Cli::Event {
            event: Event::Wallpaper { image, thumbnail },
        } => Ok(Trigger::Wallpaper(Wallpaper { image, thumbnail }).dispatch()?),
        Cli::Sync { targets_only: true } => Ok(tyrian::actions::sync_targets()?),
        Cli::Sync {
            targets_only: false,
        } => Ok(sync()?),
        Cli::Current { .. } => print_json(&current_palette()?),
        Cli::Kitty => Ok(current_palette()?.write_kitty(io::stdout().lock())?),
    }
}

fn main() -> std::process::ExitCode {
    match run(Cli::parse()) {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("tyrian: {error}");
            std::process::ExitCode::FAILURE
        }
    }
}
