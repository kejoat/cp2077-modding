# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the log parsing of scripts/check-scripts-lib.ps1 (run: python -m unittest discover -s scripts/tests).

Uses small sample logs (no game files). The formats are the real ones of the game's scc.exe and redscript 1.0.x.
"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.abspath(os.path.join(HERE, "..", "check-scripts-lib.ps1"))
PWSH = shutil.which("pwsh") or shutil.which("powershell")

SCC_FAIL = r"""[INFO - Sat, 19 Dec 2026 15:35:32 +0100] Compiling files from C:\Temp\x\r6\scripts
[ERROR - Sat, 19 Dec 2026 15:35:32 +0100] [NO_MATCHING_OVERLOAD] At C:\Temp\x\r6\scripts\.\MyMod\Thing.reds:84:12:
Can't find matching overload for the call.
[ERROR - Sat, 19 Dec 2026 15:35:32 +0100] [UNRESOLVED_REF] At C:\Temp\x\r6\scripts\OtherMod\Other.reds:7:3:
Unresolved reference
[ERROR - Sat, 19 Dec 2026 15:35:33 +0100] REDScript compilation has failed.
"""

SCC_OK = r"""[INFO - Sat, 19 Dec 2026 15:18:46 +0100] Compiling files from C:\Temp\x\r6\scripts
[INFO - Sat, 19 Dec 2026 15:18:47 +0100] Compilation complete
[INFO - Sat, 19 Dec 2026 15:18:47 +0100] Output successfully saved to C:\Temp\x\out\final.redscripts.modded
"""

R1_FAIL = "\x1b[37m\x1b[0m[\x1b[37mTRACE\x1b[0m] automatically discovered CWD: C:\\Temp\n" + r"""error[TYPE_ERR]: type mismatch: found `String` when expected `Int32`
 --> C:\Temp\x\r6\scripts\.\MyMod\Thing.reds:4:20
  |
4 |     let x: Int32 = "text";
  |                    ^^^^^^

error[UNRESOLVED_REF]: `Foo` is not defined
 --> C:\Temp\x\red4ext\plugins\Lib\Lib.reds:5:12
  |
5 |     return Foo();
  |            ^^^

[INFO] Completed with 0 warnings and 2 errors
[INFO] Compilation failed
"""

R1_OK = "[INFO] Completed with 0 warnings and 0 errors\n[INFO] Compilation complete\n"

CLI_FAIL_OLD = "\x1b[31mERROR\x1b[0m [redscript_compiler::diagnostics] Build failed\n"


@unittest.skipUnless(PWSH, "PowerShell not available")
class ParseTests(unittest.TestCase):
    def run_ps(self, func, text, extra=""):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "log.txt")
            with open(p, "w", encoding="utf-8", newline="\n") as f:
                f.write(text)
            cmd = (f". '{LIB}'; $r = @({func} @(Get-Content -LiteralPath '{p}')); "
                   "ConvertTo-Json -InputObject $r -Compress -Depth 3" + extra)
            r = subprocess.run([PWSH, "-NoProfile", "-Command", cmd], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0, r.stderr)
            return json.loads(r.stdout)

    def test_scc_errors(self):
        errs = self.run_ps("Get-SccErrors", SCC_FAIL)
        self.assertEqual(len(errs), 3)
        self.assertEqual(errs[0]["Code"], "NO_MATCHING_OVERLOAD")
        self.assertEqual(errs[0]["Line"], 84)
        self.assertTrue(errs[0]["File"].endswith(r"scripts\MyMod\Thing.reds"), errs[0]["File"])
        self.assertEqual(errs[1]["Line"], 7)
        self.assertEqual(errs[2]["File"], "")  # the final "compilation has failed" line

    def test_scc_success_has_no_errors(self):
        self.assertEqual(self.run_ps("Get-SccErrors", SCC_OK), [])
        self.assertEqual(self.run_ps("Get-SccErrors", ""), [])

    def test_redscript1_errors(self):
        errs = self.run_ps("Get-Redscript1Errors", R1_FAIL)
        self.assertEqual([e["Code"] for e in errs], ["TYPE_ERR", "UNRESOLVED_REF"])
        self.assertEqual([e["Line"] for e in errs], [4, 5])
        self.assertTrue(errs[0]["File"].endswith(r"scripts\MyMod\Thing.reds"), errs[0]["File"])

    def test_redscript1_success_and_old_cli(self):
        self.assertEqual(self.run_ps("Get-Redscript1Errors", R1_OK), [])
        self.assertEqual(len(self.run_ps("Get-Redscript1Errors", CLI_FAIL_OLD)), 1)  # 0.5.x style, exit code 0

    def test_ours_or_third_party(self):
        for f, folders, want in [
            (r"C:\T\x\r6\scripts\MyMod\Thing.reds", ["MyMod"], True),
            (r"C:\T\x\r6\scripts\MyModOther\Thing.reds", ["MyMod"], False),
            (r"C:\T\x\red4ext\plugins\Lib\Lib.reds", ["MyMod"], False),
            ("", ["MyMod"], False),
        ]:
            cmd = f". '{LIB}'; (Test-OurFile '{f}' @('{folders[0]}')).ToString()"
            r = subprocess.run([PWSH, "-NoProfile", "-Command", cmd], capture_output=True, text=True)
            self.assertEqual(r.stdout.strip(), str(want), f)


if __name__ == "__main__":
    unittest.main()
