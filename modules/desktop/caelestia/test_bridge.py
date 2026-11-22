"""Exercise both directions using the installed, pinned Caelestia CLI in a private home."""

import base64
import json
import os
import sys
import tempfile
from pathlib import Path
from subprocess import PIPE, run


def check(bin_dir, tyrian, home):
    config, state = home / "config", home / "state"
    env = dict(
        os.environ,
        HOME=str(home),
        XDG_CONFIG_HOME=str(config),
        XDG_STATE_HOME=str(state),
        XDG_CACHE_HOME=str(home / "cache"),
        XDG_DATA_HOME=str(home / "data"),
        XDG_RUNTIME_DIR=str(home / "run"),
    )
    (home / "run").mkdir(mode=0o700)
    hooks = config / "tyrian/after-publish.d"
    hooks.mkdir(parents=True)
    (hooks / "caelestia").symlink_to(bin_dir / "caelestia-tyrian-render")
    (config / "caelestia").mkdir()
    outputs = "Term Hypr Discord Spicetify Pandora Fuzzel Btop Nvtop Htop Gtk Warp Chromium Zed Cava"
    theme = {"enable" + key: False for key in outputs.split()}
    theme["enableQt"] = True
    hook = f'exec {tyrian} event wallpaper "$WALLPAPER_PATH" "$THUMBNAIL_PATH"'
    (config / "caelestia/cli.json").write_text(json.dumps({"wallpaper": {"postHook": hook}, "theme": theme}))

    def cli(*args):
        return run([bin_dir / "caelestia", *args], env=env, check=True, text=True, stdout=PIPE).stdout.strip()

    def cmd(*args):
        return run([tyrian, *args], env=env, check=True, text=True, stdout=PIPE).stdout.strip()

    image = home / "test wallpaper.png"
    image.write_bytes(
        base64.b64decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVQI12P8Xx/AwMDAxMDAwMDAAAAWgQHSH/1rrQAAAABJRU5ErkJggg=="
        )
    )
    assert cli("scheme", "get", "--name") == "tyrian"
    cmd("follow-wallpaper", "on")
    cli("wallpaper", "--file", image)
    generated = json.loads(cmd("current"))
    assert generated["name"] == "test wallpaper" and generated["seeds"]
    assert generated["desktop"]["primary"] == "#" + json.loads(cmd("caelestia"))["colours"]["primary"]
    cli("scheme", "set", "--name", "gruvbox", "--flavour", "medium", "--mode", "light")
    pinned = json.loads(cmd("current"))
    assert (pinned["name"], pinned["mode"]) == ("gruvbox/medium", "light")
    assert "seeds" not in pinned
    preset = json.loads((home / "cache/caelestia/tyrian-last-preset.json").read_text())
    native = {key: value.removeprefix("#").lower() for key, value in preset["colours"].items()}
    actual = json.loads(cmd("caelestia"))["colours"]
    assert all(actual[key] == value for key, value in native.items())
    assert all(pinned["desktop"][k] == "#" + v for k, v in native.items() if not k.startswith("term"))
    cli("wallpaper", "--file", image)
    cmd("sync")
    assert json.loads(cmd("current")) == pinned and cmd("follow-wallpaper") == "false"
    exported = json.loads((state / "caelestia/scheme.json").read_text())
    assert exported["name"] == "tyrian"
    assert exported["colours"] == json.loads(cmd("caelestia"))["colours"]
    for version in (5, 6):
        qt = (config / f"qt{version}ct/tyrian.conf").read_text()
        assert pinned["desktop"]["primary"] in qt and pinned["desktop"]["surface"] in qt
    cli("scheme", "set", "--mode", "dark")
    changed = json.loads(cmd("current"))
    assert (changed["name"], changed["mode"]) == ("gruvbox/medium", "dark")
    assert changed["desktop"]["primaryContainer"] != pinned["desktop"]["primaryContainer"]


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        check(Path(sys.argv[1]), sys.argv[2], Path(tmp))
