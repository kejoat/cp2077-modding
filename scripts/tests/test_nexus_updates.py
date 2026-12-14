# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Offline tests for `nexus.py updates` (run: python -m unittest discover -s scripts/tests)."""
import json
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import nexus  # noqa: E402


def _touch(root, rel, text=""):
    p = os.path.join(root, *rel.split("/"))
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write(text)


class ParseTests(unittest.TestCase):
    def test_staging_names(self):
        p = nexus.parse_staging_name
        self.assertEqual((p("ArchiveXL-1.29.0")["name"], p("ArchiveXL-1.29.0")["version"]), ("ArchiveXL", "1.29.0"))
        m = p("mod_settings_0.2.38_release_338315a.artifact")
        self.assertEqual((m["name"], m["version"], m["build"]), ("mod_settings", "0.2.38", "338315a"))
        r = p("red4ext-release-f4e4ea7.artifact")
        self.assertEqual((r["name"], r["version"], r["build"]), ("red4ext", None, "f4e4ea7"))
        self.assertEqual(p("redscript-v0.5.32-windows")["version"], "0.5.32")
        n = p("Some Cool Mod-1234-1-2-3-1700000000")
        self.assertEqual((n["name"], n["modId"], n["version"]), ("Some Cool Mod", 1234, "1.2.3"))

    def test_new_vortex_names(self):
        p = nexus.parse_staging_name
        a = p("Cyberware-EX 9429 1.7.2 2026-12-03T12-43Z ozVyzb31b")
        self.assertEqual((a["name"], a["modId"], a["version"]), ("Cyberware-EX", 9429, "1.7.2"))
        b = p("Dum Dum Drops Doom Doom 33137 1 2026-08-25T16-28Z MTheTjE5w")
        self.assertEqual((b["name"], b["modId"], b["version"]), ("Dum Dum Drops Doom Doom", 33137, "1"))
        c = p("CET 1.39.2 - Game version 2.51 107 1.39.2 2026-12-14T15-08Z lcXrcZ0am")
        self.assertEqual((c["name"], c["modId"], c["version"]), ("CET 1.39.2 - Game version 2.51", 107, "1.39.2"))
        d = p("Air Traffic Fix 1.0.0 38677 1 2026-11-16T15-23Z 6ZNKZcYYG")
        self.assertEqual((d["modId"], d["version"]), (38677, "1"))

    def test_pe_product_version_and_flag(self):
        with tempfile.TemporaryDirectory() as t:
            f = os.path.join(t, "x.dll")
            with open(f, "wb") as fh:
                fh.write(b"MZ" + b"\0" * 6 + "ProductVersion".encode("utf-16-le") + b"\0\0\0\0"
                         + "1.31.1+master.2.f4e4ea7".encode("utf-16-le") + b"\0\0")
            self.assertEqual(nexus.pe_product_version(f), "1.31.1+master.2.f4e4ea7")
        self.assertIn("CI build", nexus.build_flag("1.31.1+master.2.f4e4ea7", None, None))
        self.assertIsNone(nexus.build_flag("1.29.0", 1000.0, 1000.0 + 3600))
        self.assertTrue(nexus.build_flag("1.29.0", 1000.0, 1000.0 + 3 * 86400).startswith("check build:"))
        self.assertIsNone(nexus.build_flag(None, None, None))

    def test_compare(self):
        self.assertEqual(nexus.compare("1.2.0", "1.10"), -1)
        self.assertEqual(nexus.compare("v1.0", "1.0.0"), 0)
        self.assertEqual(nexus.compare("2.0", "1.9"), 1)
        self.assertIsNone(nexus.compare(None, "1.0"))


class UpdatesTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        g = self.tmp.name
        files = [
            {"relPath": "red4ext\\plugins\\ArchiveXL\\ArchiveXL.dll", "source": "ArchiveXL-1.29.0"},
            {"relPath": "red4ext\\RED4ext.dll", "source": "red4ext-release-f4e4ea7.artifact"},
            {"relPath": "archive\\pc\\mod\\cool.archive", "source": "Cool Mod-77-1-0-1700000000"},
        ]
        _touch(g, "vortex.deployment.json", json.dumps({"files": files}))
        _touch(g, "red4ext/plugins/ArchiveXL/ArchiveXL.dll")
        _touch(g, "r6/scripts/MyOwn/a.reds")
        _touch(g, "bin/x64/plugins/cyber_engine_tweaks/mods/hand/init.lua", 'local M = { version = "2.1.0" }')
        _touch(g, "archive/pc/mod/cool.archive")
        _touch(g, "archive/pc/mod/loose.archive")
        self.game = g
        self.calls = []
        self._orig = nexus._http_json
        nexus._http_json = self.fake
        self.addCleanup(lambda: setattr(nexus, "_http_json", self._orig))

    def fake(self, url, payload=None, headers=None):
        self.calls.append(url)
        if "api.github.com" in url:
            return [{"tag_name": "v9.0.0-beta", "prerelease": True}, {"tag_name": "v1.31.1", "prerelease": False,
                    "html_url": "u"}] if "RED4ext" in url else [{"tag_name": "v1.30.0", "prerelease": False}]
        q = payload["query"]
        if "legacyMods" in q:
            return {"data": {"legacyMods": {"nodes": [{"modId": 77, "name": "Cool Mod", "version": "1.1"}]}}}
        return {"data": {"mods": {"nodes": []}}}

    def test_updates(self):
        rows = {r["name"]: r for r in nexus.run_updates(self.game, "cyberpunk2077", None, False)}
        self.assertEqual(rows["ArchiveXL"]["status"], "update available")  # fixture: 1.30.0 > 1.29.0
        self.assertEqual(rows["red4ext"]["status"], "CI build (compare with the official release)")
        self.assertEqual(rows["red4ext"]["latest"], "1.31.1")  # prerelease skipped
        self.assertEqual(rows["Cool Mod"]["status"], "update available")
        self.assertEqual(rows["Cool Mod"]["latest_source"], "nexus")
        self.assertEqual(rows["hand"]["installed"], "2.1.0")
        self.assertEqual(rows["hand"]["status"], "unmanaged")
        self.assertIn("MyOwn", rows)
        self.assertIn("loose.archive", rows)
        self.assertNotIn("cool.archive", rows)  # deployed by Vortex, not listed as unmanaged
        self.assertIn("Mod", nexus.format_table(list(rows.values())))

    def test_own_mods_and_vortex_leftovers(self):
        g = self.game
        _touch(g, "r6/scripts/Mine/x.reds")
        _touch(g, ".cp2077-modding/mine.txt", "r6\\scripts\\Mine\\x.reds\n")
        _touch(g, ".cp2077-modding/mine.dirs.txt", "r6\\scripts\\Mine\n")
        _touch(g, "r6/scripts/Gone/__folder_managed_by_vortex")
        rows = {r["name"]: r for r in nexus.run_updates(g, "cyberpunk2077", None, True)}
        self.assertEqual(rows["Mine"]["status"], "own mod (deploy-mod)")
        self.assertNotIn("Gone", rows)
        self.assertEqual(rows["MyOwn"]["status"], "unmanaged")

    def test_hold_redscript(self):
        row = {"name": "redscript", "installed": "0.5.32", "latest": "1.0.5", "build": None}
        self.assertTrue(nexus._status(row, True).startswith("held on 0.5.x"))
        row["installed"] = "1.0.4"
        self.assertEqual(nexus._status(row, True), "update available")

    def test_offline_makes_no_requests(self):
        nexus.run_updates(self.game, "cyberpunk2077", None, True)
        self.assertEqual(self.calls, [])

    def test_export_and_missing_dir(self):
        ex = os.path.join(self.game, "exp.json")
        _touch(self.game, "exp.json", json.dumps([{"name": "Extra", "version": "1.0", "modId": 77}]))
        names = [r["name"] for r in nexus.run_updates(self.game, "cyberpunk2077", ex, True)]
        self.assertIn("Extra", names)
        with self.assertRaises(nexus.NexusError):
            nexus.run_updates(os.path.join(self.game, "nope"), "cyberpunk2077", None, True)


if __name__ == "__main__":
    unittest.main()
