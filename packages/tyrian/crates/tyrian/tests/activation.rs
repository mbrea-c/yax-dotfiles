#![cfg(unix)]

use std::fs;
use std::os::unix::fs::{PermissionsExt, symlink};
use std::os::unix::net::UnixListener;
use std::process::Command;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tyrian::{Palette, default_palette};

#[test]
fn publishing_commits_then_refreshes_registered_clients() -> Result<(), Box<dyn std::error::Error>>
{
    let stamp = SystemTime::now().duration_since(UNIX_EPOCH)?.as_nanos();
    let tmp = std::env::temp_dir().join(format!("tyrian-{}-{stamp}", std::process::id()));
    let state = tmp.join("state");
    let config = tmp.join("config");
    let runtime = tmp.join("run");
    let hooks = config.join("tyrian/after-publish.d");
    fs::create_dir_all(&hooks)?;
    fs::create_dir_all(runtime.join("tyrian/nvim"))?;
    let cli = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_tyrian"))
            .current_dir(&tmp)
            .env("XDG_STATE_HOME", &state)
            .env("XDG_CONFIG_HOME", &config)
            .env("XDG_RUNTIME_DIR", &runtime)
            .args(args)
            .output()
    };
    let current = || -> Result<Palette, Box<dyn std::error::Error>> {
        let output = cli(&["current"])?;
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        Ok(serde_json::from_slice(&output.stdout)?)
    };
    let mut palette = default_palette()?;
    palette.name = "configured".into();
    fs::write(
        config.join("tyrian/default.json"),
        serde_json::to_vec(&palette)?,
    )?;
    assert_eq!(current()?.name, "configured");

    fs::create_dir_all(state.join("palette"))?;
    palette.name = "legacy".into();
    fs::write(
        state.join("palette/active.json"),
        serde_json::to_vec(&palette)?,
    )?;
    assert_eq!(current()?.name, "legacy");

    let address = tmp.join("editor.sock");
    let listener = UnixListener::bind(&address)?;
    listener.set_nonblocking(true)?;
    let registry = runtime.join("tyrian/nvim");
    symlink(&address, registry.join("test-editor"))?;
    symlink(tmp.join("exited-editor"), registry.join("stale"))?;
    let hook = hooks.join("test-client");
    fs::write(
        &hook,
        "#!/bin/sh\ncat \"$XDG_STATE_HOME/tyrian/active.json\" > \"$XDG_STATE_HOME/seen.json\"\n",
    )?;
    fs::set_permissions(&hook, fs::Permissions::from_mode(0o700))?;
    palette.name = "selected".into();
    fs::write(tmp.join("selected.json"), serde_json::to_vec(&palette)?)?;
    let output = cli(&["publish", "selected.json"])?;
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    assert_eq!(current()?.name, "selected");
    assert_eq!(
        fs::read(state.join("seen.json"))?,
        fs::read(state.join("tyrian/active.json"))?
    );
    assert!(!registry.join("stale").is_symlink());
    let (socket, _) = listener.accept()?;
    // macOS rejects SO_RCVTIMEO once the peer has closed; the message is already buffered.
    let _ = socket.set_read_timeout(Some(Duration::from_secs(1)));
    let (kind, method, args): (u8, String, Vec<String>) = rmp_serde::from_read(socket)?;
    assert_eq!((kind, method.as_str()), (2, "nvim_command"));
    assert_eq!(args, ["colorscheme tyrian"]);

    // Each adapter and custom hook runs once, including those after a failure.
    for (name, status) in [("kitty", 7), ("caelestia", 0), ("test-client", 0)] {
        let path = hooks.join(name);
        fs::write(
            &path,
            format!("#!/bin/sh\necho {name} >> \"$XDG_STATE_HOME/calls\"\nexit {status}\n"),
        )?;
        fs::set_permissions(path, fs::Permissions::from_mode(0o700))?;
    }
    palette.name = "saved despite hook error".into();
    fs::write(tmp.join("selected.json"), serde_json::to_vec(&palette)?)?;
    let failed = cli(&["event", "scheme", "selected.json"])?;
    assert!(!failed.status.success());
    assert!(String::from_utf8_lossy(&failed.stderr).contains("palette saved"));
    assert_eq!(current()?.name, palette.name);
    let calls = fs::read_to_string(state.join("calls"))?;
    let mut names: Vec<_> = calls.lines().collect();
    names.sort_unstable();
    assert_eq!(names, ["caelestia", "kitty", "test-client"]);
    // A pinned selection ignores wallpaper notifications without running any actions.
    assert!(cli(&["event", "wallpaper", "unused.png"])?.status.success());
    assert_eq!(fs::read_to_string(state.join("calls"))?, calls);

    fs::remove_dir_all(&tmp)?;
    Ok(())
}
