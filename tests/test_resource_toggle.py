import importlib.util
import subprocess
import tempfile
import types
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).parents[1]


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


resource_mode = load_module("resource_mode", ROOT / "scripts" / "resource_mode.py")
patch_resource_toggle = load_module("patch_resource_toggle", ROOT / "tools" / "patch_resource_toggle.py")


class ResourceModeTests(unittest.TestCase):
    def test_saving_mode_persists_state_and_disables_service(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            state_file = Path(temp_dir) / "resource-saving"
            with (
                patch.object(resource_mode, "STATE_FILE", state_file),
                patch.object(resource_mode.subprocess, "run") as run,
            ):
                run.return_value = types.SimpleNamespace(stdout="loaded")
                resource_mode.set_mode("saving")

            self.assertEqual(state_file.read_text().strip(), "true")
            self.assertEqual(
                run.call_args_list[-1].args[0],
                ["systemctl", "--user", "disable", "--now", resource_mode.SERVICE],
            )

    def test_normal_mode_restores_state_and_enables_service(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            state_file = Path(temp_dir) / "resource-saving"
            state_file.write_text("true\n")
            with (
                patch.object(resource_mode, "STATE_FILE", state_file),
                patch.object(resource_mode.subprocess, "run") as run,
            ):
                run.return_value = types.SimpleNamespace(stdout="loaded")
                resource_mode.set_mode("normal")

            self.assertEqual(state_file.read_text().strip(), "false")
            self.assertEqual(run.call_args_list[-1].args[0][2], "enable")

    def test_service_failure_restores_previous_state(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            state_file = Path(temp_dir) / "resource-saving"
            state_file.write_text("false\n")
            failure = subprocess.CalledProcessError(
                1, ["systemctl"], stderr="service manager unavailable"
            )
            with (
                patch.object(resource_mode, "STATE_FILE", state_file),
                patch.object(
                    resource_mode.subprocess,
                    "run",
                    side_effect=[types.SimpleNamespace(stdout="loaded"), failure],
                ),
            ):
                with self.assertRaisesRegex(RuntimeError, "service manager unavailable"):
                    resource_mode.set_mode("saving")

            self.assertEqual(state_file.read_text(), "false\n")

    def test_missing_service_still_toggles_the_hud(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            state_file = Path(temp_dir) / "resource-saving"
            with (
                patch.object(resource_mode, "STATE_FILE", state_file),
                patch.object(
                    resource_mode.subprocess,
                    "run",
                    return_value=types.SimpleNamespace(stdout="not-found"),
                ) as run,
            ):
                resource_mode.set_mode("saving")

            self.assertEqual(state_file.read_text().strip(), "true")
            run.assert_called_once()


class DockPatchTests(unittest.TestCase):
    def test_moves_button_into_clock_group_idempotently(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            bar = Path(temp_dir) / "Bar.qml"
            clock = Path(temp_dir) / "Clock.qml"
            bar.write_text(
                "ColumnLayout {\n"
                + patch_resource_toggle.OLD_BAR_BUTTON
                + "    component EntryWrapper: Item {}\n}\n"
            )
            clock.write_text("ColumnLayout {\n" + patch_resource_toggle.CLOCK_MARKER + "\n}\n")

            self.assertTrue(patch_resource_toggle.patch_layout(bar, clock))
            self.assertFalse(patch_resource_toggle.patch_layout(bar, clock))
            self.assertNotIn("ResourceSaverButton {", bar.read_text())
            self.assertEqual(clock.read_text().count("ResourceSaverButton {"), 1)
            self.assertLess(clock.read_text().index("ResourceSaverButton {"), clock.read_text().index("Lecture"))

    def test_fails_without_modifying_unknown_clock_layout(self):
        with tempfile.TemporaryDirectory() as temp_dir:
            bar = Path(temp_dir) / "Bar.qml"
            clock = Path(temp_dir) / "Clock.qml"
            bar.write_text("ColumnLayout {\n" + patch_resource_toggle.OLD_BAR_BUTTON + "}\n")
            clock.write_text("ColumnLayout {}\n")

            with self.assertRaises(ValueError):
                patch_resource_toggle.patch_layout(bar, clock)

            self.assertEqual(
                bar.read_text(),
                "ColumnLayout {\n" + patch_resource_toggle.OLD_BAR_BUTTON + "}\n",
            )
            self.assertEqual(clock.read_text(), "ColumnLayout {}\n")


if __name__ == "__main__":
    unittest.main()
