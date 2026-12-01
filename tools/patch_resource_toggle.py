#!/usr/bin/env python3
"""Place the HUD resource-mode button with Caelestia's clock controls."""
import os
import sys
from pathlib import Path

OLD_BAR_BUTTON = "    ResourceSaverButton {\n        Layout.alignment: Qt.AlignHCenter\n    }\n\n"
CLOCK_MARKER = "    }\n\n    // ── Lecture et écriture de shell.json"
CLOCK_BUTTON = "        ResourceSaverButton {\n            Layout.alignment: Qt.AlignHCenter\n            inactiveColour: root.colour\n        }\n"


def replace_file(path: Path, content: str) -> None:
    temporary = path.with_suffix(path.suffix + ".tmp")
    temporary.write_text(content, encoding="utf-8")
    os.chmod(temporary, path.stat().st_mode)
    os.replace(temporary, path)


def patch_layout(bar_path: Path, clock_path: Path) -> bool:
    original_bar = bar_path.read_text(encoding="utf-8")
    original_clock = clock_path.read_text(encoding="utf-8")
    bar_content = original_bar
    clock_content = original_clock

    if bar_content.count(OLD_BAR_BUTTON) > 1:
        raise ValueError(f"Found multiple resource buttons in {bar_path}")
    if OLD_BAR_BUTTON in bar_content:
        bar_content = bar_content.replace(OLD_BAR_BUTTON, "", 1)
    if "ResourceSaverButton {" in bar_content:
        raise ValueError(f"Found an unexpected resource button in {bar_path}")

    if "ResourceSaverButton {" not in clock_content:
        if clock_content.count(CLOCK_MARKER) != 1:
            raise ValueError(f"Could not find the expected clock insertion point in {clock_path}")
        clock_content = clock_content.replace(CLOCK_MARKER, CLOCK_BUTTON + CLOCK_MARKER, 1)
    elif clock_content.count("ResourceSaverButton {") > 1:
        raise ValueError(f"Found multiple resource buttons in {clock_path}")

    if bar_content != original_bar:
        replace_file(bar_path, bar_content)
    if clock_content != original_clock:
        replace_file(clock_path, clock_content)
    return bar_content != original_bar or clock_content != original_clock


def main() -> int:
    if len(sys.argv) != 3:
        print("Usage: patch_resource_toggle.py <bar.qml> <clock.qml>", file=sys.stderr)
        return 2
    try:
        changed = patch_layout(Path(sys.argv[1]), Path(sys.argv[2]))
    except (OSError, ValueError) as error:
        print(error, file=sys.stderr)
        return 1
    print("Moved resource toggle into dock clock controls" if changed else "Resource toggle already in dock clock controls")
    return 0


if __name__ == "__main__":
    sys.exit(main())
