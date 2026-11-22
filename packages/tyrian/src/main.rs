use std::env;
use std::error::Error;
use std::ffi::OsString;
use std::io::{self, Write};
use std::path::Path;
use tyrian::{
    Mode, Palette, PaletteLimits, activate, analyze_wallpaper_tuned, configured_default,
    current_palette, follows_wallpaper, read_palette, sample_image, set_follow_wallpaper, sync,
    wallpaper_changed,
};

const USAGE: &str = "Usage:
  tyrian default
  tyrian wallpaper IMAGE [--light] [--ansi H,C,L] [--background H,C,L] [--foreground H,C,L]
  tyrian caelestia [PALETTE.json]
  tyrian publish PALETTE.json|-
  tyrian follow-wallpaper [on [--light|--dark]|off|config]
  tyrian event wallpaper IMAGE [THUMBNAIL]
  tyrian sync
  tyrian current
  tyrian kitty";

fn wallpaper(image: &Path, flags: &[OsString]) -> Result<Palette, Box<dyn Error>> {
    let mut mode = Mode::Dark;
    let mut limits = PaletteLimits::default();
    let mut args = flags.iter();
    while let Some(flag) = args.next() {
        if flag == "--light" {
            mode = Mode::Light;
            continue;
        }
        let role = flag
            .to_str()
            .and_then(|flag| flag.strip_prefix("--"))
            .and_then(|name| limits.role_mut(name))
            .ok_or(USAGE)?;
        *role = args
            .next()
            .and_then(|value| value.to_str())
            .ok_or("a limit needs H,C,L")?
            .parse()?;
    }
    Ok(analyze_wallpaper_tuned(&sample_image(image)?, mode, limits).palette)
}

fn print_json(value: &impl serde::Serialize) -> Result<(), Box<dyn Error>> {
    let mut stdout = io::stdout().lock();
    serde_json::to_writer_pretty(&mut stdout, value)?;
    writeln!(stdout)?;
    Ok(())
}

fn run() -> Result<(), Box<dyn Error>> {
    let args = env::args_os().skip(1).collect::<Vec<_>>();
    let command = args.first().and_then(|value| value.to_str()).unwrap_or("");
    match (command, args.get(1..).unwrap_or_default()) {
        ("default", []) => print_json(&configured_default()?),
        ("wallpaper", [image, flags @ ..]) => print_json(&wallpaper(Path::new(image), flags)?),
        ("caelestia", [path]) => print_json(&read_palette(Path::new(path))?.caelestia()),
        ("publish", [path]) if path == "-" => {
            Ok(activate(&serde_json::from_reader(io::stdin().lock())?)?)
        }
        ("publish", [path]) => Ok(activate(&read_palette(Path::new(path))?)?),
        ("follow-wallpaper", []) => print_json(&follows_wallpaper()?),
        ("follow-wallpaper", [choice]) => {
            let follow = match choice.to_str() {
                Some("on") => Some(true),
                Some("off") => Some(false),
                Some("config") => None,
                _ => return Err(USAGE.into()),
            };
            Ok(set_follow_wallpaper(follow, None)?)
        }
        ("follow-wallpaper", [on, mode]) if on == "on" => {
            let mode = match mode.to_str() {
                Some("--light") => Mode::Light,
                Some("--dark") => Mode::Dark,
                _ => return Err(USAGE.into()),
            };
            Ok(set_follow_wallpaper(Some(true), Some(mode))?)
        }
        ("event", [event, path, rest @ ..]) if event == "wallpaper" && rest.len() <= 1 => Ok(
            wallpaper_changed(Path::new(path), rest.first().map(Path::new))?,
        ),
        ("sync", []) => Ok(sync()?),
        ("kitty", []) => {
            current_palette()?.write_kitty(io::stdout().lock())?;
            Ok(())
        }
        ("current", []) => print_json(&current_palette()?),
        ("caelestia", []) => print_json(&current_palette()?.caelestia()),
        ("--help" | "-h", []) => {
            println!("{USAGE}");
            Ok(())
        }
        _ => Err(USAGE.into()),
    }
}

fn main() -> std::process::ExitCode {
    match run() {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("tyrian: {error}");
            std::process::ExitCode::FAILURE
        }
    }
}
