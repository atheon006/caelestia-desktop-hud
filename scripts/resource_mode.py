#!/usr/bin/env python3
"""Toggle the desktop resource-saving mode and its depth-preload service."""
import os
import subprocess
import sys
from pathlib import Path

STATE_FILE = Path.home() / ".local" / "state" / "caelestia" / "resource-saving"
SERVICE = "caelestia-depth-preload.service"


def write_state(value: str) -> None:
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = STATE_FILE.with_suffix(".tmp")
    temporary_path.write_text(value + "\n", encoding="utf-8")
    os.replace(temporary_path, STATE_FILE)


def set_mode(mode: str) -> None:
    if mode not in ("saving", "normal"):
        raise ValueError(f"Unknown resource mode: {mode}")

    previous_state = STATE_FILE.read_text(encoding="utf-8") if STATE_FILE.exists() else None
    new_state = "true" if mode == "saving" else "false"
    write_state(new_state)

    try:
        unit = subprocess.run(
            ["systemctl", "--user", "show", SERVICE, "--property=LoadState", "--value"],
            check=True,
            capture_output=True,
            text=True,
        )
        if unit.stdout.strip() == "not-found":
            return

        action = "disable" if mode == "saving" else "enable"
        subprocess.run(
            ["systemctl", "--user", action, "--now", SERVICE],
            check=True,
            capture_output=True,
            text=True,
        )
    except (FileNotFoundError, subprocess.CalledProcessError) as error:
        if previous_state is None:
            STATE_FILE.unlink(missing_ok=True)
        else:
            write_state(previous_state.rstrip("\n"))
        detail = getattr(error, "stderr", None) or str(error)
        raise RuntimeError(f"Could not update {SERVICE}: {detail.strip()}") from error


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: resource_mode.py <saving|normal>", file=sys.stderr)
        return 2
    try:
        set_mode(sys.argv[1])
    except (ValueError, RuntimeError) as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
