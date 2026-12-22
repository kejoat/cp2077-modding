# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""scripts/mod_texts.py (language files of a mod) and the rebuild rule of scripts/build-outputs.ps1.

Run: python -m unittest discover -s scripts/tests
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
sys.path.insert(0, os.path.join(REPO, "scripts"))

import mod_texts as M  # noqa: E402

EN = {"X-Mod": "My Mod", "X-a-Name": "An option", "X-a-Desc": "What it does.", "X-Text-N": "{name} and {count} more",
      "X-Text-Sep": ", "}


def texts(**own):
    return {"en-us": dict(EN), **{k.replace("_", "-"): v for k, v in own.items()}}


class Checker(unittest.TestCase):
    def errors(self, lang="de-de", **own):
        return M.check({"en-us": dict(EN), lang: {k.replace("_", "-"): v for k, v in own.items()}})[0]

    def test_every_translatable_mod_passes(self):
        for mod in sorted(os.listdir(os.path.join(REPO, "mods"))):
            if os.path.isdir(M.text_dir(mod)):
                self.assertEqual(M.check(M.load(M.text_dir(mod)))[0], [], mod)

    def test_missing_texts_are_listed_not_fatal(self):
        errors, _, missing = M.check(texts(de_de={"X-Mod": "Mein Mod"}))
        self.assertEqual(errors, [])
        self.assertEqual(missing, {"de-de": ["X-a-Name", "X-a-Desc", "X-Text-N", "X-Text-Sep"]})

    def test_broken_texts(self):
        self.assertEqual(self.errors(X_Text_N="{count} weitere nach {name}"), [])  # the order is free
        for bad in ("{name} und mehr", "{name} {count} {count}", "{Name} {count}", "{name} {count", "{name}{count}}"):
            self.assertEqual(len(self.errors(X_Text_N=bad)), 1, bad)
        self.assertEqual(len(self.errors(X_a_Desc="x" * 201)), 1)
        self.assertEqual(self.errors(X_a_Desc="x" * 200), [])
        self.assertEqual(len(self.errors(X_a_Name="x" * 37)), 1)
        for bad in ("", "  ", "a\nb", "a\u200bb", "a\u202eb", "<Rich>a", " a"):
            self.assertEqual(len(self.errors(X_a_Name=bad)), 1, repr(bad))
        self.assertEqual(self.errors(X_Text_Sep=" / "), [])  # the English one has a space too
        self.assertIn("unknown key", self.errors(X_b="a")[0])
        self.assertIn("not a language", self.errors("xx-xx", X_a_Name="a")[0])
        self.assertEqual(len(self.errors("zh-cn", X_a_Name="\u300ca\u300d")), 2)  # not in the game's font

    def test_wide_letters_are_only_a_note(self):
        errors, warnings, _ = M.check(texts(jp_jp={"X-a-Name": "\u5b57" * 25}))
        self.assertEqual((errors, len(warnings)), ([], 1))

    def test_chinese_labels_fit_on_one_line(self):
        self.assertEqual(self.errors("zh-cn", X_a_Name="\u5b57" * 16), [])  # 32 wide
        self.assertEqual(self.errors("zh-cn", X_a_Name="\u201c" + "\u5b57" * 14 + "\u201d"), [])
        for bad in ("\u5b57" * 16 + "a", "\u201c" + "\u5b57" * 15 + "\u201d"):  # quotation marks count 2
            found = self.errors("zh-cn", X_a_Name=bad)
            self.assertEqual(len(found), 1, bad)
            self.assertIn("at most 32", found[0])
        self.assertEqual(self.errors("zh-cn", X_a_Desc="\u5b57" * 17), [])  # labels only

    def test_key_hash(self):
        self.assertEqual(M.fnv1a32(""), 0x811C9DC5)
        self.assertEqual(M.fnv1a32("a"), 0xE40C292C)
        self.assertGreater(min(M.fnv1a32(k) for k in EN), M.GAME_IDS_BELOW)


class Build(unittest.TestCase):
    def test_archive_sources(self):
        t = texts(zh_cn={"X-a-Name": "\u9009\u9879"})
        with tempfile.TemporaryDirectory() as d:
            M.build("my-mod", t, "MyMod", d)
            folder = os.path.join(d, "json", "mod", "my_mod", "localization")
            self.assertEqual(sorted(os.listdir(folder)), ["en-us.json.json", "zh-cn.json.json"])
            self.assertEqual(M.verify(t, folder), [])
            with open(os.path.join(folder, "zh-cn.json.json"), encoding="utf-8") as f:
                entries = json.load(f)["Data"]["RootChunk"]["root"]["Data"]["entries"]
            # a missing text is filled in with English, so no key is ever shown
            self.assertEqual({e["secondaryKey"]: e["femaleVariant"] for e in entries}, {**EN, "X-a-Name": "\u9009\u9879"})
            t["zh-cn"]["X-Mod"] = "changed"
            self.assertEqual(M.verify(t, folder), ["zh-cn"])
            with open(os.path.join(d, "MyMod.archive.xl"), encoding="utf-8") as f:
                xl = f.read()
            # the first language is ArchiveXL's fallback for all others
            self.assertLess(xl.index("en-us: mod\\my_mod\\localization\\en-us.json"), xl.index("zh-cn:"))

    def test_english_is_first_whatever_else_exists(self):
        with tempfile.TemporaryDirectory() as d:
            for lang in ("zh-cn", "ar-ar", "en-us"):
                with open(os.path.join(d, lang + ".json"), "w", encoding="utf-8") as f:
                    json.dump(EN, f)
            self.assertEqual(list(M.load(d)), ["en-us", "ar-ar", "zh-cn"])

    def test_double_keys_are_refused(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "en-us.json"), "w", encoding="utf-8") as f:
                f.write('{"X-a": "1", "X-a": "2"}')
            with self.assertRaises(M.TextError):
                M.load(d)


class Table(unittest.TestCase):
    def test_round_trip(self):
        t = texts(zh_cn={"X-a-Name": "\u9009\u9879", "X-Text-Sep": "\u3001"})
        table = M.export_csv(t, ["zh-cn"])
        self.assertEqual(M.import_csv(table, t, "zh-cn"), (t["zh-cn"], []))
        self.assertEqual(M.import_csv(table, texts(), "zh-cn"), (t["zh-cn"], []))
        self.assertIn("{name} {count}", table)

    def test_semicolons_and_problems(self):
        table = ("key;en-us;de-de\r\nX-Mod;My Mod;Mein Mod \r\nX-a-Name;Old text;Option\r\nX-zzz;?;Weg\r\n"
                 'X-Text-N;"{name} and {count} more";{name} usw.\r\nX-a-Desc;What it does.;\r\n')
        new, problems = M.import_csv(table, texts(de_de={"X-a-Desc": "Bleibt."}), "de-de")
        self.assertEqual(new, {"X-a-Desc": "Bleibt.", "X-Mod": "Mein Mod", "X-a-Name": "Option"})
        self.assertEqual([p.split(":")[0] for p in problems], ["X-a-Name", "X-zzz", "X-Text-N"])

    def test_missing_column(self):
        with self.assertRaises(M.TextError):
            M.import_csv("key,en-us\r\nX-Mod,My Mod\r\n", texts(), "de-de")


@unittest.skipUnless(shutil.which("pwsh"), "PowerShell 7 not found")
class Rebuild(unittest.TestCase):
    """An archive older than its language files is built again, so a deploy never ships old texts."""

    def test_outdated(self):
        with tempfile.TemporaryDirectory() as d:
            os.mkdir(os.path.join(d, "in"))
            for name, inputs in (("a.json", True), ("b.json", False)):
                m = {"outputs": ["out.bin"], "build": "b.ps1", "tool": "manual"}
                if inputs:
                    m["inputs"] = ["in"]
                with open(os.path.join(d, name), "w", encoding="utf-8") as f:
                    json.dump(m, f)
            src, out = os.path.join(d, "in", "x.json"), os.path.join(d, "out.bin")

            def outdated():
                cmd = (f". '{os.path.join(REPO, 'scripts', 'build-outputs.ps1')}'; foreach ($n in 'a', 'b') {{ "
                       f"@(Get-OutdatedOutputs '{d}' (Get-Content \"{d}/$n.json\" -Raw | ConvertFrom-Json)).Count }}")
                r = subprocess.run(["pwsh", "-NoProfile", "-Command", cmd], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, r.stderr)
                return r.stdout.split()

            open(src, "w").close()
            self.assertEqual(outdated(), ["1", "1"])  # missing
            open(out, "w").close()
            for p, t in ((src, 1000), (os.path.join(d, "in"), 1000), (out, 2000)):
                os.utime(p, (t, t))
            self.assertEqual(outdated(), ["0", "0"])
            os.utime(src, (3000, 3000))
            self.assertEqual(outdated(), ["1", "0"])  # only with inputs


if __name__ == "__main__":
    unittest.main()
