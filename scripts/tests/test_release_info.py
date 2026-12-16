# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the Nexus changelog text of scripts/release-info.ps1 (run: python -m unittest discover -s scripts/tests).

Runs the script in a scratch repo copy (one fake mod, no Nexus mapping, no git tags: the newest section only).
"""
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "release-info.ps1")
PWSH = shutil.which("pwsh") or shutil.which("powershell")

CHANGELOG = """<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Changelog

## 1.2.3

### Summary

- The settings page is shorter: the fine-tuning numbers (timings, thresholds,
  layout and the debug log) are now behind a new switch.
  All values stay as they were.
- New setting General > Foo (on).
- Not yet tested in the game.
- Fixed a crash. Untested. Also faster.

### Details

Issue #1. Developer text.
"""


@unittest.skipUnless(PWSH, "PowerShell not available")
class NexusTextTests(unittest.TestCase):
    def run_script(self, changelog):
        with tempfile.TemporaryDirectory() as root:
            os.makedirs(os.path.join(root, "scripts"))
            os.makedirs(os.path.join(root, ".github"))
            os.makedirs(os.path.join(root, "mods", "fake-mod"))
            shutil.copy(SCRIPT, os.path.join(root, "scripts", "release-info.ps1"))
            with open(os.path.join(root, ".github", "nexus-mods.json"), "w", encoding="utf-8") as f:
                f.write('{"mods": {}}')
            with open(os.path.join(root, "mods", "fake-mod", "CHANGELOG.md"), "w", encoding="utf-8", newline="\n") as f:
                f.write(changelog)
            out = os.path.join(root, "out")
            env = os.environ.copy()
            env.pop("GITHUB_OUTPUT", None)
            r = subprocess.run([PWSH, "-NoProfile", "-File", os.path.join(root, "scripts", "release-info.ps1"),
                                "-Tag", "fake-mod-v1.2.3", "-OutDir", out],
                               capture_output=True, text=True, env=env)
            text = notes = None
            p = os.path.join(out, "changelog-fake-mod.txt")
            if os.path.exists(p):
                with open(p, encoding="utf-8") as f:
                    text = f.read()
                with open(os.path.join(out, "notes-fake-mod.md"), encoding="utf-8-sig") as f:
                    notes = f.read()
            return r, text, notes

    def test_wrapped_bullet_is_joined_and_test_status_dropped(self):
        r, text, notes = self.run_script(CHANGELOG)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(text.splitlines(), [
            "Version 1.2.3",
            "The settings page is shorter: the fine-tuning numbers (timings, thresholds, layout and the debug log) "
            "are now behind a new switch. All values stay as they were.",
            "New setting General > Foo (on).",
            "Fixed a crash. Also faster.",
        ])
        # GitHub notes keep everything
        self.assertIn("Not yet tested in the game.", notes)
        self.assertIn("Untested.", notes)
        self.assertIn("Issue #1.", notes)

    def test_missing_summary_fails(self):
        r, text, _ = self.run_script(CHANGELOG.replace("### Summary", "### Other"))
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("no '### Summary'", r.stdout + r.stderr)
        self.assertIsNone(text)


if __name__ == "__main__":
    unittest.main()
