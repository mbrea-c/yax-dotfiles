"""Connect the packaged Caelestia CLI to Tyrian at its wallpaper and scheme boundaries."""

import fcntl
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

from caelestia import main as native_main
from caelestia import parser
from caelestia.subcommands import scheme as scheme_command
from caelestia.utils import paths, scheme, theme, wallpaper

TYRIAN = "@tyrian@"
STATE = paths.state_dir / "tyrian"
ROLES = STATE / "caelestia" / "default"
LAST_PRESET = paths.c_cache_dir / "tyrian-last-preset.json"


def tyrian(*args, **kwargs):
    return subprocess.run([TYRIAN, *args], check=True, text=True, **kwargs)


@contextmanager
def locked(file, mode=fcntl.LOCK_EX):
    STATE.mkdir(parents=True, exist_ok=True)
    with (STATE / file).open("a") as lock:
        fcntl.flock(lock, mode)
        yield


def install_catalog():
    # A per-build directory of links preserves the native catalogue (including
    # added/removed presets on upgrades) and gives Tyrian one writable entry.
    native = paths.scheme_data_dir
    key = hashlib.sha256(os.fsencode(native) + b"\0" + os.fsencode(STATE)).hexdigest()[:16]
    catalog = paths.c_cache_dir / "tyrian-catalog" / key
    catalog.mkdir(parents=True, exist_ok=True)
    for entry in [*native.iterdir(), ROLES.parent]:
        name = "tyrian" if entry == ROLES.parent else entry.name
        try:
            (catalog / name).symlink_to(entry, target_is_directory=True)
        except FileExistsError:
            pass
    scheme.scheme_data_dir = catalog


def as_palette(selected):
    colors = selected["colours"]
    terminal = [f"term{i}" for i in range(16)]

    def color(key):
        return "#" + colors[key].removeprefix("#").lower()

    return {
        "name": f"{selected['name']}/{selected['flavour']}",
        "mode": selected["mode"],
        "background": color("surface"),
        "foreground": color("onSurface"),
        "accent": color("primary"),
        "ansi": [color(key) for key in terminal],
        "desktop": {key: color(key) for key in colors if key not in terminal},
    }


def import_preset(source):
    if source["name"] == "dynamic":
        tyrian("follow-wallpaper", "on", "--" + source["mode"])
    elif source["name"] == "tyrian":
        tyrian("sync")
    else:
        tyrian("event", "scheme", "-", input=json.dumps(as_palette(source)))
        paths.atomic_dump(LAST_PRESET, source)


@contextmanager
def staged_scheme(restore_preset=False):
    # Native setters save intermediate name/flavour/mode combinations. Let them
    # resolve normally in private; the visible scheme is committed by Tyrian.
    with tempfile.TemporaryDirectory(prefix="tyrian-caelestia-") as tmp:
        real = scheme.scheme_path
        scheme.scheme_path = Path(tmp) / "scheme.json"
        try:
            if real.is_file():
                scheme.scheme_path.write_bytes(real.read_bytes())
            if restore_preset and LAST_PRESET.is_file():
                active = json.loads(tyrian("current", stdout=subprocess.PIPE).stdout)
                try:
                    preset = json.loads(LAST_PRESET.read_text())
                    imported = as_palette(preset)
                    roles = imported.pop("desktop")
                    if all(active.get(k) == v for k, v in imported.items()) and all(
                        active["desktop"].get(k) == v for k, v in roles.items()
                    ):
                        paths.atomic_dump(scheme.scheme_path, preset)
                except (FileNotFoundError, ValueError, TypeError, KeyError):
                    pass  # The cached native preset is optional.
            yield
        finally:
            scheme.scheme_path = real


def select_scheme(args):
    if args.name == "dynamic" or (
        args.mode
        and not args.name
        and not args.random
        and tyrian("follow-wallpaper", stdout=subprocess.PIPE).stdout.strip() == "true"
    ):
        flags = ["--" + args.mode] if args.mode else []
        tyrian("follow-wallpaper", "on", *flags)
        return

    source = None

    def capture(colors, mode):
        nonlocal source
        selected = scheme.get_scheme()
        source = dict(
            name=selected.name, flavour=selected.flavour, variant=selected.variant, mode=mode, colours=colors
        )

    with locked("caelestia-render.lock", fcntl.LOCK_SH), staged_scheme(restore_preset=True):
        # Only the final callback is replaced. Native validation and preset
        # resolution run against a consistent snapshot of the catalogue.
        scheme_command.apply_colours = capture
        args.cls(args).run()
    if source:
        import_preset(source)


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else None
    if command not in ("scheme", "wallpaper"):
        return native_main()
    install_catalog()
    if not ROLES.is_dir():
        # A manual CLI invocation can precede the shell's systemd startup.
        with locked("caelestia-render.lock"):
            if not ROLES.is_dir():
                export_scheme()

    if sys.argv[1:3] == ["scheme", "set"]:
        _, args = parser.parse_args()
        select_scheme(args)
    elif command == "scheme":
        with locked("caelestia-render.lock", fcntl.LOCK_SH):
            native_main()
    else:
        _, args = parser.parse_args()
        if not (args.file or args.random):
            args.cls(args).run()
            return
        # Native wallpaper operations replace several symlinks before invoking
        # postHook. Serialize them so the image and thumbnail describe one event.
        with locked("caelestia-wallpaper.lock"), staged_scheme():
            args.no_smart = True
            scheme.get_scheme().update_colours = lambda: None
            wallpaper.apply_colours = lambda colors, mode: None
            args.cls(args).run()


def render_qtct(colors):
    # QPalette::ColorRole order. Qt 6.6 added Accent after PlaceholderText.
    roles = [
        "onSurface",
        "surfaceContainerHigh",
        "surfaceBright",
        "surfaceContainerHighest",
        "surfaceDim",
        "outline",
        "onSurface",
        "onSurface",
        "onSurface",
        "surface",
        "background",
        "shadow",
        "primary",
        "onPrimary",
        "klink",
        "kvisited",
        "surfaceContainer",
        "surface",
        "surfaceContainerHigh",
        "onSurface",
        "onSurfaceVariant",
    ]
    disabled = {"onSurface": "outline", "primary": "surfaceContainerHighest", "onPrimary": "onSurfaceVariant"}
    for version in (5, 6):
        keys = roles + (["primary"] if version == 6 else [])
        normal = ", ".join("#" + colors[k] for k in keys)
        muted = ", ".join("#" + colors[disabled.get(k, k)] for k in keys)
        file = paths.config_dir / f"qt{version}ct" / "tyrian.conf"
        # Both platform plugins watch their config directory for replacements.
        paths.atomic_write(
            file,
            f"[ColorScheme]\nactive_colors={normal}\ninactive_colors={normal}\ndisabled_colors={muted}\n",
        )


def export_scheme():
    exported = json.loads(tyrian("caelestia", stdout=subprocess.PIPE).stdout)
    exported["name"] = "tyrian"
    colors, mode = exported["colours"], exported["mode"]
    paths.atomic_write(ROLES / f"{mode}.txt", "".join(f"{name} {value}\n" for name, value in colors.items()))
    paths.atomic_dump(paths.scheme_path, exported)
    (ROLES / ("light.txt" if mode == "dark" else "dark.txt")).unlink(missing_ok=True)
    return colors, mode


def render():
    with locked("caelestia-render.lock"):
        colors, mode = export_scheme()
        theme.apply_colours(colors, mode)
        if paths.get_config().get("theme", {}).get("enableQt", True):
            render_qtct(colors)
