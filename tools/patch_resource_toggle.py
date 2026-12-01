#!/usr/bin/env python3
"""Add the HUD resource-mode button to Caelestia's vertical bar."""
import os
import sys
from pathlib import Path

MARKER = "    component EntryWrapper: Item {"
BUTTON = "    ResourceSaverButton {\n        Layout.alignment: Qt.AlignHCenter\n    }\n\n"


def patch_bar(path: Path) -> bool:
    content = path.read_text(encoding="utf-8")
    if "ResourceSaverButton {" in content:
        return False
    if content.count(MARKER) != 1:
        raise ValueError(f"Could not find the expected bar insertion point in {path}")

    updated = content.replace(MARKER, BUTTON + MARKER, 1)
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(updated, encoding="utf-8")
    os.chmod(temporary, path.stat().st_mode)
    os.replace(temporary, path)
    return True


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: patch_resource_toggle.py <bar.qml>", file=sys.stderr)
        return 2
    try:
        changed = patch_bar(Path(sys.argv[1]))
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1
    print("Added resource toggle to dock" if changed else "Resource toggle already present")
    return 0


if __name__ == "__main__":
    sys.exit(main())
