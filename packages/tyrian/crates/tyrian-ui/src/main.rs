mod server;

use std::error::Error;
use std::fs::File;
use std::io::{self, BufReader, Write};
use std::path::Path;
use tyrian::{
    Mode, QuantizedRgb, SAMPLE_BYTES, analyze_seed_tuned, analyze_wallpaper_tuned, config::Config,
    configured_default, current_palette, sample_image,
};

const PAGE: &str = include_str!("../web/index.html");
const STYLE: &str = include_str!("../web/style.css");
const SCRIPT: &str = include_str!("../web/app.js");

fn run() -> Result<(), Box<dyn Error>> {
    let mut paths: Vec<_> = std::env::args_os().skip(1).collect();
    if paths.len() == 1 && matches!(paths[0].to_str(), Some("--help" | "-h")) {
        println!(
            "Usage:\n  tyrian-ui [--serve] [--ansi H,C,L] [--background H,C,L] [--foreground H,C,L] [--wallpaper IMAGE | --light-wallpaper IMAGE | PALETTE.json] ..."
        );
        return Ok(());
    }

    let serve = paths.first().is_some_and(|arg| arg == "--serve");
    if serve {
        paths.remove(0);
    }

    let defaults = Config::load()?.palette_limits;
    let mut palettes = vec![if serve {
        current_palette()?
    } else {
        configured_default()?
    }];
    let mut analyses = vec![None];
    for (name, color, mode) in [
        ("Ocean", QuantizedRgb(57, 119, 191), Mode::Dark),
        ("Copper", QuantizedRgb(193, 117, 55), Mode::Dark),
        ("Overcast", QuantizedRgb(128, 128, 128), Mode::Dark),
        ("Daylight", QuantizedRgb(84, 133, 89), Mode::Light),
    ] {
        let analysis = analyze_seed_tuned(color, mode, defaults);
        let mut palette = analysis.palette.clone();
        palette.name = name.into();
        palettes.push(palette);
        analyses.push(Some(analysis));
    }
    let mut sample = [0; SAMPLE_BYTES];
    for (index, pixel) in sample.chunks_exact_mut(3).enumerate() {
        let color = match index {
            0..512 => [57, 119, 191],
            512..768 => [64, 133, 65],
            768..1012 => [185, 129, 36],
            _ => [234, 62, 72],
        };
        pixel.copy_from_slice(&color);
    }
    let mixed = analyze_wallpaper_tuned(&sample, Mode::Dark, defaults);
    let mut palette = mixed.palette.clone();
    palette.name = "Forest and sky (sample)".into();
    palettes.push(palette);
    let mixed_index = analyses.len();
    analyses.push(Some(mixed));

    let mut samples = vec![(mixed_index, sample.to_vec())];
    let mut initial = None;
    let mut inputs = paths.into_iter();
    let mut limits = defaults;
    while let Some(input) = inputs.next() {
        if let Some(role) = input
            .to_str()
            .and_then(|s| s.strip_prefix("--"))
            .and_then(|name| limits.role_mut(name))
        {
            let value = inputs.next().ok_or("a limit needs H,C,L")?;
            *role = value
                .to_str()
                .ok_or("a limit needs numeric values")?
                .parse()?;
            continue;
        }
        if input == "--wallpaper" || input == "--light-wallpaper" {
            let light = input == "--light-wallpaper";
            let path = inputs
                .next()
                .ok_or("a wallpaper option needs an image path")?;
            let path = Path::new(&path);
            let pixels =
                sample_image(path).map_err(|error| format!("{}: {error}", path.display()))?;
            let analysis = analyze_wallpaper_tuned(
                &pixels,
                if light { Mode::Light } else { Mode::Dark },
                limits,
            );
            let mut palette = analysis.palette.clone();
            palette.name = path
                .file_stem()
                .unwrap_or_default()
                .to_string_lossy()
                .into_owned();
            if light {
                palette.name.push_str(" (light)");
            }
            initial.get_or_insert(palettes.len());
            samples.push((palettes.len(), pixels.to_vec()));
            palettes.push(palette);
            analyses.push(Some(analysis));
        } else {
            let file = File::open(&input)
                .map_err(|error| format!("{}: {error}", input.to_string_lossy()))?;
            palettes.push(
                serde_json::from_reader(BufReader::new(file))
                    .map_err(|error| format!("{}: {error}", input.to_string_lossy()))?,
            );
            analyses.push(None);
        }
    }
    // Escape HTML's script delimiter before embedding user-supplied palette names.
    let views: Vec<_> = palettes.iter().map(tyrian::Palette::editor_view).collect();
    let data = serde_json::to_string(&views)?.replace('<', "\\u003c");
    let page = PAGE
        .replace("/* STYLES */", STYLE)
        .replace("/* SCRIPT */", SCRIPT)
        .replace("/* PALETTES */", &data)
        .replace(
            "/* ANALYSES */",
            &serde_json::to_string(&analyses)?.replace('<', "\\u003c"),
        )
        .replace(
            "/* SAMPLE */",
            &serde_json::to_string(
                &serde_json::json!({ "initial": initial.unwrap_or(0), "samples": samples, "served": serve, "defaultLimits": defaults }),
            )?,
        );
    if serve {
        return server::serve(&page, defaults);
    }
    io::stdout().lock().write_all(page.as_bytes())?;
    Ok(())
}

fn main() -> std::process::ExitCode {
    match run() {
        Ok(()) => std::process::ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("tyrian-ui: {error}");
            std::process::ExitCode::FAILURE
        }
    }
}
