# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Consistency checks for the CPModCore plugin that need no build and no game.

- The .reds files next to the DLL are exactly the ones Main.cpp adds to the script compilation.
- Every class and static native declared in those .reds files is registered in Main.cpp with the same return type
  and parameters (a declared native without a registration is a fatal script validation error in the game).
- The version is the same in CMakeLists.txt, the CHANGELOG and the README.
- No mod in the repository still uses the pre-0.3.0 module name, and every CP* module a mod checks for exists.
- check-addresses.py parses the resolver lists in Addresses.hpp and finds hash immediates in a PE's .text section.

Run: python -I -m unittest discover -s mods/cpmodcore/tests
"""

from __future__ import annotations

import importlib.util
import re
import struct
import tempfile
import unittest
from pathlib import Path

MOD = Path(__file__).resolve().parent.parent
MODS = MOD.parent
NATIVE = MOD / "native"
PLUGIN = MOD / "red4ext" / "plugins" / "CPModCore"
MAIN_CPP = NATIVE / "src" / "Main.cpp"

# redscript parameter type -> RTTI type name passed to AddParam / SetReturnType
REDS_TO_RTTI = {
    "Int32": "Int32",
    "String": "String",
    "Bool": "Bool",
    "ref<inkLogicController>": "handle:inkWidgetLogicController",
}


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def parse_reds(path: Path) -> tuple[str, str, dict[str, tuple[str, list[tuple[str, str]]]]]:
    """Returns (module, class, {native: (return type, [(param, type)])}) of a plugin .reds file."""
    text = read(path)
    module = re.search(r"(?m)^module\s+(\S+)", text).group(1)
    cls = re.search(r"public abstract native class (\w+)", text).group(1)
    natives = {}
    for name, params, ret in re.findall(
            r"public static native func (\w+)\(([^)]*)\)\s*->\s*([\w<>]+)\s*;", text):
        plist = []
        for part in filter(None, (p.strip() for p in params.split(","))):
            pname, ptype = (x.strip() for x in part.split(":", 1))
            plist.append((pname, ptype))
        natives[name] = (ret, plist)
    return module, cls, natives


def parse_main() -> tuple[list[str], dict[str, dict[str, tuple[str, list[tuple[str, str]]]]]]:
    """Returns (added .reds files, {"Module.Class": {native: (return type, [(param, rtti type)])}})."""
    text = read(MAIN_CPP)
    scripts = re.findall(r'AddScript\(folder, L"([^"]+)"\)', text)
    consts = dict(re.findall(r'constexpr const char\* (k\w+ClassName) = "([^"]+)";', text))
    storage = {g: consts[k] for g, k in re.findall(r"(g\w+Class) = new \(\w+\) AbstractNativeClass\((k\w+)\);", text)}
    var_class = {v: storage[g] for v, g in re.findall(r"auto& (\w+) = \*(g\w+Class);", text)}
    classes: dict[str, dict] = {name: {} for name in consts.values()}
    current = None
    for line in text.splitlines():
        m = re.search(r'AddStatic\((\w+), "(\w+)", &\w+, "(\w+)"\)', line)
        if m:
            var, name, ret = m.groups()
            current = (var_class[var], name)
            classes[var_class[var]][name] = (ret, [])
            continue
        m = re.search(r'AddParam\(fn, "([^"]+)", "(\w+)"\)', line)
        if m and current:
            classes[current[0]][current[1]][1].append((m.group(2), m.group(1)))
    return scripts, classes


class PluginConsistency(unittest.TestCase):
    def test_shipped_reds_are_added_by_the_dll(self):
        shipped = sorted(p.name for p in PLUGIN.glob("*.reds"))
        added, _ = parse_main()
        self.assertEqual(shipped, sorted(added))
        self.assertEqual(len(added), len(set(added)))

    def test_declared_natives_are_registered(self):
        _, classes = parse_main()
        declared = set()
        for reds in PLUGIN.glob("*.reds"):
            module, cls, natives = parse_reds(reds)
            full = f"{module}.{cls}"
            declared.add(full)
            self.assertIn(full, classes, f"{reds.name}: class {full} is not registered in Main.cpp")
            registered = classes[full]
            self.assertEqual(sorted(natives), sorted(registered), f"{full}: declared vs. registered natives")
            for name, (ret, params) in natives.items():
                rret, rparams = registered[name]
                self.assertEqual(REDS_TO_RTTI[ret], rret, f"{full}.{name}: return type")
                self.assertEqual([(p, REDS_TO_RTTI[t]) for p, t in params], rparams, f"{full}.{name}: parameters")
        self.assertEqual(declared, set(classes), "every registered class has a .reds declaration")

    def test_module_and_file_names(self):
        for reds in PLUGIN.glob("*.reds"):
            module, cls, _ = parse_reds(reds)
            self.assertEqual(reds.stem, module, f"{reds.name}: file name = module name")
            self.assertTrue(module.startswith("CP") and cls.startswith("CP"), f"{reds.name}: CP* prefix")

    def test_plugin_identity(self):
        main = read(MAIN_CPP)
        cmake = read(NATIVE / "CMakeLists.txt")
        self.assertIn('aInfo->name = L"CPModCore";', main)
        self.assertIn('constexpr const char* kModLogName = "CPModCore";', main)
        self.assertRegex(cmake, r"add_library\(CPModCore SHARED")
        self.assertIn('/../red4ext/plugins/CPModCore"', cmake)
        self.assertIn(r"red4ext\plugins\CPModCore\CPModCore.dll", read(NATIVE / "build.ps1"))
        self.assertIn(r'L"\\red4ext\\logs\\CPModCore"', read(NATIVE / "src" / "ModLog.cpp"))

    def test_version_is_the_same_everywhere(self):
        cmake = re.search(r"project\(CPModCore VERSION (\d+\.\d+\.\d+)", read(NATIVE / "CMakeLists.txt")).group(1)
        changelog = re.search(r"(?m)^##\s+v?(\d+\.\d+\.\d+)", read(MOD / "CHANGELOG.md")).group(1)
        readme = re.search(r"Status: \*\*(\d+\.\d+\.\d+)", read(MOD / "README.md")).group(1)
        self.assertEqual(cmake, changelog)
        self.assertEqual(cmake, readme)
        self.assertIn("RED4EXT_V1_SEMVER(CPMC_VERSION_MAJOR, CPMC_VERSION_MINOR, CPMC_VERSION_PATCH)", read(MAIN_CPP))


class ModsUseThePlugin(unittest.TestCase):
    def test_no_mod_uses_the_old_names(self):
        for reds in MODS.glob("*/r6/scripts/**/*.reds"):
            text = read(reds)
            self.assertNotIn('ModuleExists("BreachSolver.Native")', text, reds)
            self.assertNotRegex(text, r"\bBreachSolverNative\.\w+\(", reds)
        self.assertFalse((MODS / "breach-solver" / "red4ext").exists(), "breach-solver must not ship the plugin")
        self.assertFalse((MODS / "breach-solver" / "native").exists(), "the plugin source lives in cpmodcore")

    def test_checked_cp_modules_exist(self):
        plugin_modules = {parse_reds(p)[0] for p in PLUGIN.glob("*.reds")}
        script_modules = set()
        checked = {}
        for reds in MODS.glob("*/r6/scripts/**/*.reds"):
            text = read(reds)
            script_modules.update(re.findall(r"(?m)^module\s+(\S+)", text))
            for name in re.findall(r'ModuleExists\("(CP\w*)"\)', text):
                checked.setdefault(name, reds)
        for name, where in checked.items():
            self.assertTrue(name in plugin_modules or name in script_modules, f"{where}: unknown module {name}")
        self.assertIn("CPBreach", checked, "breach-solver checks for CPBreach")


def load_check_addresses():
    spec = importlib.util.spec_from_file_location("check_addresses", NATIVE / "check-addresses.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class CheckAddresses(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ca = load_check_addresses()
        cls.lists = NATIVE / "src" / "Addresses.hpp"

    def test_default_dll_path(self):
        self.assertEqual(self.ca.DEFAULT_DLL, PLUGIN / "CPModCore.dll")

    def test_resolver_lists_parse(self):
        lists = self.ca.read_lists(self.lists)
        self.assertTrue(lists["loader"], "LOADER list")
        self.assertTrue(lists["vtable"], "VTABLE list")
        self.assertTrue(lists["stub"], "STUB list")
        for kind in lists["loader"].values():
            self.assertIn(kind, ("Func", "Ptr", "Vtbl"))
        own = self.ca.read_own(self.lists)
        self.assertEqual({"RttiFunction_ctor", "NativeStaticFunction_vtbl", "NativeHandlerCount"}, set(own))
        radio = self.ca.read_radio(self.lists)
        self.assertTrue(radio, "RADIO list")
        for _, (value, kind, decorated) in radio.items():
            self.assertEqual(kind, "Func")
            self.assertTrue(decorated.startswith("?"), decorated)
            self.assertLess(value, 2 ** 32)

    def test_finds_hash_immediates_in_text_only(self):
        # A minimal PE: DOS stub with e_lfanew, PE header, no optional header, two sections.
        text_raw, data_raw = 0x200, 0x300
        pe = 0x40
        image = bytearray(0x400)
        image[0:2] = b"MZ"
        struct.pack_into("<I", image, 0x3C, pe)
        image[pe:pe + 4] = b"PE\0\0"
        struct.pack_into("<HH", image, pe + 4, 0x8664, 2)
        struct.pack_into("<H", image, pe + 20, 0)
        for i, (name, ptr) in enumerate(((b".text", text_raw), (b".rdata", data_raw))):
            entry = pe + 24 + 40 * i
            image[entry:entry + 8] = name.ljust(8, b"\0")
            struct.pack_into("<II", image, entry + 16, 0x100, ptr)
        struct.pack_into("<I", image, text_raw + 0x10, 0x11223344)
        struct.pack_into("<I", image, data_raw + 0x10, 0x55667788)
        with tempfile.TemporaryDirectory() as tmp:
            dll = Path(tmp) / "x.dll"
            dll.write_bytes(bytes(image))
            data, sections = self.ca.read_pe_sections(dll)
        self.assertEqual([s[0] for s in sections], [".text", ".rdata"])
        in_text, elsewhere = self.ca.find_hashes(data, sections, {"A": 0x11223344, "B": 0x55667788, "C": 0x01020304})
        self.assertEqual(set(in_text), {"A"})
        self.assertEqual(set(elsewhere), {"B"})


if __name__ == "__main__":
    unittest.main()
