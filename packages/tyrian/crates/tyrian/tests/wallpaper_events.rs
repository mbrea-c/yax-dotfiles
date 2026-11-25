use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Output};
use std::time::{SystemTime, UNIX_EPOCH};

struct Desktop(PathBuf);

impl Desktop {
    fn new() -> Self {
        let stamp = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let root =
            std::env::temp_dir().join(format!("tyrian-events-{}-{stamp}", std::process::id()));
        for path in ["state/caelestia/wallpaper", "config/tyrian", "run"] {
            fs::create_dir_all(root.join(path)).unwrap();
        }
        Self(root)
    }

    fn command(&self, args: &[&str]) -> Command {
        let mut command = Command::new(env!("CARGO_BIN_EXE_tyrian"));
        command
            .current_dir(&self.0)
            .args(args)
            .env("HOME", &self.0)
            .env("XDG_STATE_HOME", self.0.join("state"))
            .env("XDG_CONFIG_HOME", self.0.join("config"))
            .env("XDG_RUNTIME_DIR", self.0.join("run"));
        command
    }

    fn run(&self, args: &[&str]) -> Output {
        let output = self.command(args).output().unwrap();
        assert!(
            output.status.success(),
            "{args:?}: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        output
    }

    fn current(&self) -> Value {
        serde_json::from_slice(&self.run(&["current"]).stdout).unwrap()
    }

    fn follows(&self) -> bool {
        serde_json::from_slice(&self.run(&["follow-wallpaper"]).stdout).unwrap()
    }

    fn display(&self, path: &Path) {
        fs::write(
            self.0.join("state/caelestia/wallpaper/path.txt"),
            path.to_str().unwrap(),
        )
        .unwrap();
    }
}

impl Drop for Desktop {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[cfg(unix)]
#[test]
fn targets_follow_the_selection_and_sync_retries_refreshes() {
    use std::os::unix::fs::MetadataExt;

    let d = Desktop::new();
    let path = d.0.join("config/app/tyrian");
    let config_file = d.0.join("config/tyrian/config.json");
    let calls = d.0.join("calls");
    // Invoke the installed shell explicitly. The second argument must reach it literally.
    let mut config = serde_json::json!({
        "defaultScheme": "catppuccin-frappe",
        "targets": {"app": {
            "path": path,
            "text": "@tyrian(background)@ @tyrian(ansi.1)@ @tyrian(editor.panel)@ @tyrian(desktop.primary)@",
            "onChange": ["sh", "-c", "echo \"$2\" >> \"$1\"", "--", calls, "$(false); a b"]
        }}
    });
    fs::write(&config_file, config.to_string()).unwrap();
    let expected = |p: Value| {
        [
            &p["background"],
            &p["ansi"][1],
            &p["editor"]["panel"],
            &p["desktop"]["primary"],
        ]
        .map(|color| color.as_str().unwrap())
        .join(" ")
    };

    d.run(&["sync", "--targets-only"]);
    assert_eq!(fs::read_to_string(&path).unwrap(), expected(d.current()));
    assert!(!d.0.join("state/tyrian/active.json").exists());
    let first_file = fs::metadata(&path).unwrap().ino();
    d.run(&["select", "catppuccin-frappe"]);
    assert_eq!(fs::metadata(&path).unwrap().ino(), first_file);
    assert_eq!(fs::read_to_string(&calls).unwrap(), "$(false); a b\n");

    d.run(&["select", "gruvbox"]);
    assert_eq!(fs::read_to_string(&path).unwrap(), expected(d.current()));
    assert_ne!(fs::metadata(&path).unwrap().ino(), first_file);
    assert_eq!(fs::read_to_string(&calls).unwrap().lines().count(), 2);
    let gruvbox = d.current();
    let installed = fs::read(&path).unwrap();

    for template in [
        "@tyrian(ansi.16)@",
        "@tyrian(desktop.typo)@",
        "@tyrian(foreground",
    ] {
        config["targets"]["zzz"] = serde_json::json!({"path": d.0.join("bad"), "text": template});
        fs::write(&config_file, config.to_string()).unwrap();
        let result = d
            .command(&["select", "catppuccin-frappe"])
            .output()
            .unwrap();
        assert!(!result.status.success());
        let error = String::from_utf8(result.stderr).unwrap();
        assert!(
            error.contains("zzz") && (error.contains("role") || error.contains("unterminated"))
        );
        assert_eq!(d.current(), gruvbox);
        assert_eq!(fs::read(&path).unwrap(), installed);
    }

    config["targets"].as_object_mut().unwrap().remove("zzz");
    let hook = config["targets"]["app"]["onChange"].take();
    config["targets"]["app"]["onChange"] = serde_json::json!(["sh", "-c", "exit 7"]);
    fs::write(&config_file, config.to_string()).unwrap();
    let failed = d
        .command(&["select", "catppuccin-frappe"])
        .output()
        .unwrap();
    assert!(!failed.status.success());
    assert_eq!(fs::read_to_string(&path).unwrap(), expected(d.current()));
    let saved_file = fs::metadata(&path).unwrap().ino();
    config["targets"]["app"]["onChange"] = hook;
    fs::write(&config_file, config.to_string()).unwrap();
    d.run(&["sync"]);
    assert_eq!(fs::metadata(&path).unwrap().ino(), saved_file);
    assert_eq!(fs::read_to_string(&calls).unwrap().lines().count(), 3);
}

#[test]
fn named_palettes_complete_then_pin_the_resolved_colors() {
    let d = Desktop::new();
    let config = serde_json::json!({
        "defaultScheme": "catppuccin-frappe",
        "followWallpaper": true,
        "palettes": {
            "dusk": {
                "seeds": ["#787080", "#83a598"],
                "background": "#282828",
                "foreground": "#ebdbb2",
                "ansi": [null, "#fa6450"],
                "editor": {"edge": "#775599"},
                "desktop": {"primary": "#cbb8ef"}
            },
            "empty": {"seeds": []},
            "oversize": {"seeds": ["#ffffff"], "ansi": vec![Value::Null; 17]},
            "reserved": {"seeds": ["#ffffff"], "desktop": {"term1": "#ffffff"}}
        }
    });
    fs::write(d.0.join("config/tyrian/config.json"), config.to_string()).unwrap();
    let names = String::from_utf8(d.run(&["schemes"]).stdout).unwrap();
    for name in ["catppuccin-frappe", "gruvbox", "dusk"] {
        assert!(names.lines().any(|line| line == name));
    }
    let frappe = d.current();
    assert_eq!(frappe["background"], "#303446");
    assert_eq!(frappe["ansi"][4], "#8caaee");
    assert!(frappe["desktop"]["onPrimary"].is_string());

    d.run(&["select", "dusk"]);
    let palette = d.current();
    assert_eq!(palette["name"], "dusk");
    assert_eq!(palette["seeds"], config["palettes"]["dusk"]["seeds"]);
    assert_eq!(palette["ansi"][0], "#282828");
    assert_eq!(palette["ansi"][1], "#fa6450");
    assert_eq!(palette["ansi"][7], "#ebdbb2");
    assert_eq!(palette["ansi"].as_array().unwrap().len(), 16);
    assert_eq!(palette["editor"]["edge"], "#775599");
    assert!(palette["editor"]["panel"].is_string());
    assert!(palette["editor"]["gutter"].is_string());
    let stored: Value =
        serde_json::from_slice(&fs::read(d.0.join("state/tyrian/active.json")).unwrap()).unwrap();
    assert_eq!(stored, palette);
    assert_eq!(
        d.run(&["current", "--editor"]).stdout,
        d.run(&["current"]).stdout
    );
    assert_eq!(palette["desktop"]["primary"], "#cbb8ef");
    assert!(palette["desktop"]["surface"].is_string());
    assert!(!d.follows());

    for invalid in ["unknown", "empty", "oversize", "reserved"] {
        let result = d.command(&["select", invalid]).output().unwrap();
        assert!(!result.status.success());
        assert!(String::from_utf8_lossy(&result.stderr).contains(invalid));
        assert_eq!(d.current(), palette);
    }
    // A pin is a portable snapshot, even if the original preset is removed.
    fs::remove_file(d.0.join("config/tyrian/config.json")).unwrap();
    d.run(&["sync"]);
    assert_eq!(d.current(), palette);
    d.run(&["select", "gruvbox"]);
    assert_eq!(d.current()["ansi"][4], "#83a598");
}

#[test]
fn fixed_follow_and_configured_selections_survive_wallpaper_events() {
    let d = Desktop::new();
    let first = d.0.join("first image.ppm");
    let second = d.0.join("second.ppm");
    fs::write(&first, b"P3\n2 1\n255\n255 128 16  20 30 40\n").unwrap();
    fs::write(&second, b"P3\n2 1\n255\n16 12 160  10 200 72\n").unwrap();
    let a = first.to_str().unwrap();
    let b = second.to_str().unwrap();
    let base = d.current();
    assert!(!d.follows());
    d.run(&["follow-wallpaper", "on"]); // A first login can have no wallpaper yet.
    assert!(d.follows());
    assert_eq!(d.current(), base);

    d.display(&first);
    d.run(&["event", "wallpaper", a, a]);
    let one = d.current();
    assert_eq!(one["name"], "first image");
    d.display(&second);
    d.run(&["event", "wallpaper", a, a]);
    assert_eq!(d.current(), one);
    d.run(&["event", "wallpaper", b, b]);
    let two = d.current();
    assert_eq!(two["name"], "second");
    assert_ne!(one["ansi"], two["ansi"]);

    let preset = d.0.join("preset.json");
    fs::write(&preset, base.to_string()).unwrap();
    d.run(&["publish", preset.to_str().unwrap()]);
    assert!(!d.follows());
    fs::write(
        d.0.join("config/tyrian/config.json"),
        r#"{"followWallpaper":true}"#,
    )
    .unwrap();
    d.run(&["event", "wallpaper", b, b]);
    d.run(&["sync"]);
    assert_eq!(d.current(), base);

    d.run(&["follow-wallpaper", "config"]);
    assert!(d.follows());
    assert_eq!(d.current(), two);
    fs::write(
        d.0.join("config/tyrian/config.json"),
        r#"{"followWallpaper":false}"#,
    )
    .unwrap();
    assert!(!d.follows());
    d.display(&first);
    d.run(&["event", "wallpaper", a, a]);
    assert_eq!(d.current(), two);
    d.run(&["follow-wallpaper", "on", "--light"]);
    assert_eq!(d.current()["mode"], "light");
    fs::write(&first, b"broken image").unwrap();
    let before = d.current();
    assert!(
        !d.command(&["event", "wallpaper", a, a])
            .status()
            .unwrap()
            .success()
    );
    d.run(&["sync"]);
    assert_eq!(d.current(), before);
}

#[test]
fn wallpaper_events_and_cli_share_configured_limits_with_local_flag_overrides() {
    let d = Desktop::new();
    let image = d.0.join("sample.ppm");
    fs::write(&image, b"P3\n1 1\n255\n48 96 128\n").unwrap();
    let image = image.to_str().unwrap();
    let cli = |flags: &[&str]| -> Value {
        let mut args = vec!["wallpaper", image];
        args.extend_from_slice(flags);
        serde_json::from_slice(&d.run(&args).stdout).unwrap()
    };
    let flags = ["--ansi", "22,50%,0.38"];
    let overridden = cli(&flags);
    let locked = cli(&["--ansi", "0,0,0"]);
    assert_ne!(overridden["ansi"], locked["ansi"]);
    fs::write(
        d.0.join("config/tyrian/config.json"),
        r#"{"followWallpaper":true,"paletteLimits":{"ansi":{"hue":0,"chroma":"0%","lightness":0}}}"#,
    ).unwrap();
    assert_eq!(cli(&[]), locked);
    assert_eq!(cli(&flags), overridden);
    d.display(Path::new(image));
    d.run(&["event", "wallpaper", image]);
    assert_eq!(d.current()["ansi"], locked["ansi"]);
    assert_eq!(cli(&[]), locked);
}

#[test]
fn sync_upgrades_an_existing_pin_without_inventing_seeds_or_pinning_the_default() {
    let d = Desktop::new();
    let active = d.0.join("state/tyrian/active.json");
    d.run(&["sync"]);
    assert!(!active.exists());
    d.run(&["follow-wallpaper", "off"]);
    let target = fs::read_link(&active).unwrap();
    let mut legacy = d.current();
    legacy.as_object_mut().unwrap().remove("seeds");
    legacy.as_object_mut().unwrap().remove("editor");
    legacy.as_object_mut().unwrap().remove("desktop");
    // Old pins without seeds or desktop roles recover the Material palette from their accent.
    let accent = serde_json::from_value(legacy["accent"].clone()).unwrap();
    let mode = serde_json::from_value(legacy["mode"].clone()).unwrap();
    let desktop = serde_json::to_value(tyrian::Palette::wallpaper(accent, mode).desktop).unwrap();
    fs::write(&active, legacy.to_string()).unwrap();
    d.run(&["sync"]);
    let saved: Value = serde_json::from_slice(&fs::read(&active).unwrap()).unwrap();
    assert_eq!(fs::read_link(active).unwrap(), target);
    assert_eq!(saved["desktop"], desktop);
    assert_eq!(saved["ansi"], legacy["ansi"]);
    assert!(saved.get("seeds").is_none());
    assert!(saved["editor"]["panel"].is_string());
}

#[test]
fn a_manual_pin_wins_a_concurrent_wallpaper_update() {
    let d = Desktop::new();
    let wallpaper = d.0.join("current.ppm");
    fs::write(&wallpaper, b"P3\n1 1\n255\n16 40 100\n").unwrap();
    d.display(&wallpaper);
    let preset = d.current();
    fs::write(d.0.join("preset.json"), preset.to_string()).unwrap();
    let wall = wallpaper.to_str().unwrap();
    d.run(&["follow-wallpaper", "on"]);
    let mut update = d
        .command(&["event", "wallpaper", wall, wall])
        .spawn()
        .unwrap();
    let mut pin = d.command(&["publish", "preset.json"]).spawn().unwrap();
    assert!(update.wait().unwrap().success());
    assert!(pin.wait().unwrap().success());
    assert!(!d.follows());
    assert_eq!(d.current(), preset);
}
