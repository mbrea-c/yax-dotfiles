"""Reload the user's Linux Kitty processes once SIGUSR1 is safe to deliver."""

import os
import signal
import sys
import time
from pathlib import Path

RELOAD = signal.SIGUSR1
MASK = 1 << (RELOAD - 1)


def reload_if_ready(pid):
    try:
        fd = os.pidfd_open(pid)
        try:
            # Pin the process before inspecting it so PID reuse cannot redirect the signal.
            info = dict(line.split(":", 1) for line in Path(f"/proc/{pid}/status").read_text().splitlines())
            if (
                info["Name"].strip() not in {"kitty", ".kitty-wrapped"}
                or int(info["Uid"].split()[1]) != os.geteuid()
            ):
                return True
            if info["State"].strip().startswith("Z"):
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
                sys.exit(f"Kitty is still starting. Run tyrian sync to retry PIDs {pending}.")
            time.sleep(0.05)
