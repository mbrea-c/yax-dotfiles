"""Reload the user's Linux Kitty processes once SIGUSR1 is safe to deliver."""

import os
import signal
import sys
import time
from pathlib import Path

RELOAD = signal.SIGUSR1
MASK = 1 << (RELOAD - 1)
KITTY_EXECUTABLES = {"kitty", ".kitty-wrapped"}
# These entry points share the terminal's process name but don't host windows.
HELPER_COMMANDS = {b"kitten", b"runpy", b"list-fonts", b"icat", b"complete"}


def is_helper(proc):
    args = (proc / "cmdline").read_bytes().split(b"\0", 3)
    if len(args) < 2:
        return False
    command = args[1]
    if command == b"+" and len(args) >= 3:
        return args[2] in HELPER_COMMANDS
    return command == b"@" or (
        command.startswith(b"+") and command[1:] in HELPER_COMMANDS
    )


def reload_if_ready(pid):
    try:
        fd = os.pidfd_open(pid)
        try:
            # Pin the process before inspecting it so PID reuse cannot redirect the signal.
            proc = Path(f"/proc/{pid}")
            info = dict(line.split(":", 1) for line in (proc / "status").read_text().splitlines())
            if (
                info["Name"].strip() not in KITTY_EXECUTABLES
                or int(info["Uid"].split()[1]) != os.geteuid()
                or info["State"].strip().startswith("Z")
            ):
                return True
            # The hook is also named kitty. Its Bash subprocess can match pgrep.
            executable = (proc / "exe").readlink().name.removesuffix(" (deleted)")
            if executable not in KITTY_EXECUTABLES or is_helper(proc):
                return True
            # Kitty reads kitty.conf before blocking SIGUSR1 for its signalfd.
            # A signal in that interval would terminate a newly opened terminal.
            if not (int(info["SigBlk"], 16) | int(info["SigCgt"], 16)) & MASK:
                return False
            signal.pidfd_send_signal(fd, RELOAD)
        finally:
            os.close(fd)
    except (FileNotFoundError, ProcessLookupError):
        pass
    return True


if __name__ == "__main__":
    pending = [int(pid) for pid in sys.stdin]
    deadline = time.monotonic() + 5
    while pending:
        pending = [pid for pid in pending if not reload_if_ready(pid)]
        if pending:
            if time.monotonic() >= deadline:
                pids = ", ".join(map(str, pending))
                print(
                    f"Kitty reload skipped for PIDs {pids}: no SIGUSR1 reload handler became ready. "
                    "Run tyrian sync to retry.",
                    file=sys.stderr,
                )
                break
            time.sleep(0.05)
