"""Source the new configuration in each Zathura instance on this session bus."""

import os
import sys
from pathlib import Path

import dbus


def main():
    address = os.environ.get("DBUS_SESSION_BUS_ADDRESS")
    if not address:
        runtime = os.environ.get("XDG_RUNTIME_DIR")
        if not runtime or not (Path(runtime) / "bus").is_socket():
            return 0
    bus = dbus.SessionBus()
    failed = False
    for name in bus.list_names():
        if not name.startswith("org.pwmt.zathura.PID-"):
            continue
        try:
            window = bus.get_object(name, "/org/pwmt/zathura", introspect=False)
            if window.SourceConfig(dbus_interface="org.pwmt.zathura"):
                continue
            error = "SourceConfig returned false"
        except dbus.DBusException as exc:
            if exc.get_dbus_name() in {
                "org.freedesktop.DBus.Error.NameHasNoOwner",
                "org.freedesktop.DBus.Error.ServiceUnknown",
            }:
                continue  # The window closed during the reload.
            error = str(exc)
        print(f"{name}: {error}", file=sys.stderr)
        failed = True
    return int(failed)


if __name__ == "__main__":
    sys.exit(main())
