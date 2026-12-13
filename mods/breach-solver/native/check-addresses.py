# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Static address check for RED4ext plugins built with RED4ext.SDK.

The SDK resolves game addresses lazily through RED4ext by 32-bit hash
(UniversalRelocFunc/Ptr/Vtbl with a constant from Detail/AddressHashes.hpp).
When RED4ext's address database (bin/x64/cyberpunk2077_addresses.json) lacks
a hash, the SDK shows the "Address Resolver" dialog and terminates the game, at
the first call of that code path. This script finds every SDK hash the built
DLL contains as a code immediate and checks it against the game's database:

  1. Every SDK hash constant found in the DLL's .text section must be listed in
     src/Addresses.hpp (LOADER, VTABLE or STUB), so the plugin's own resolver
     knows how to serve it and the load-time preflight covers it.
  2. Every LOADER hash must exist in the address database, and point into the
     right section (Func -> code segment 1).
  3. VTABLE/STUB hashes are never asked from RED4ext; they are reported only.
  4. Every OWN hash (game addresses the plugin uses directly, with the value
     in Addresses.hpp because the SDK has no constant for them) must exist in
     the database, in the right section (Func -> .text, Vtbl -> .rdata,
     Ptr -> not .text).
  5. Every RADIO hash (optional Wwise functions for CPRadio, BSN_RADIO_HASHES)
     must exist in the database, in .text, and its entry's "secondary hash"
     must be the SHA-256 of the MSVC decorated name listed next to it: that
     proves the hash is exactly that function with that signature.

With --report-only (no lists) it just reports the SDK hashes of any DLL and
which of them the database lacks, e.g. to vet a third-party plugin.

Exit code 0: all good; 1: a check failed; 2: usage/input error.
Standard library only. Run with: python -I check-addresses.py --help
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_DLL = HERE.parent / "red4ext" / "plugins" / "BreachSolverNative" / "BreachSolverNative.dll"
DEFAULT_LISTS = HERE / "src" / "Addresses.hpp"
SEGMENT_NAMES = {1: ".text", 2: ".rdata", 3: ".data"}


def fail_usage(msg: str) -> None:
    print(f"check-addresses: {msg}", file=sys.stderr)
    sys.exit(2)


# ---- SDK ----

def read_sdk(include_dir: Path) -> tuple[dict[str, int], dict[str, str]]:
    """Returns {name: hash} from Detail/AddressHashes.hpp and {name: kind} from the reloc uses."""
    hashes_file = include_dir / "RED4ext" / "Detail" / "AddressHashes.hpp"
    if not hashes_file.is_file():
        fail_usage(f"not an SDK include folder (no {hashes_file})")
    text = hashes_file.read_text(encoding="utf-8")
    hashes = {
        name: int(value, 0)
        for name, value in re.findall(
            r"constexpr\s+std::uint32_t\s+(\w+)\s*=\s*(0x[0-9A-Fa-f]+|\d+)\s*(?:[uU][lL]?|[lL][uU]?)?\s*;", text
        )
    }
    if not hashes:
        fail_usage(f"no hash constants found in {hashes_file}")
    kinds: dict[str, str] = {}
    use = re.compile(
        r"UniversalReloc(Func|Ptr|Vtbl)\b[^;]{0,400}?[\(\{]\s*Detail::AddressHashes::(\w+)\s*[\)\}]", re.S
    )
    for header in include_dir.rglob("*.hpp"):
        body = header.read_text(encoding="utf-8", errors="replace")
        if "AddressHashes::" not in body:
            continue
        for kind, name in use.findall(body):
            kinds.setdefault(name, kind)
    return hashes, kinds


# ---- DLL ----

def read_pe_sections(path: Path) -> tuple[bytes, list[tuple[str, int, int]]]:
    """Returns the file bytes and [(name, raw offset, raw size)]."""
    data = path.read_bytes()
    if data[:2] != b"MZ":
        fail_usage(f"{path} is not a PE file")
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    if data[pe:pe + 4] != b"PE\0\0":
        fail_usage(f"{path} is not a PE file")
    count = struct.unpack_from("<H", data, pe + 6)[0]
    opt_size = struct.unpack_from("<H", data, pe + 20)[0]
    sections = []
    offset = pe + 24 + opt_size
    for _ in range(count):
        name = data[offset:offset + 8].rstrip(b"\0").decode("ascii", "replace")
        raw_size, raw_ptr = struct.unpack_from("<II", data, offset + 16)
        sections.append((name, raw_ptr, raw_size))
        offset += 40
    return data, sections


def find_hashes(data: bytes, sections, hashes: dict[str, int]) -> tuple[dict[str, int], dict[str, int]]:
    """Hash constants found in .text (code immediates) and elsewhere in the file."""
    text = [(ptr, ptr + size) for name, ptr, size in sections if name == ".text"]
    if not text:
        fail_usage("DLL has no .text section")
    in_text: dict[str, int] = {}
    elsewhere: dict[str, int] = {}
    for name, value in hashes.items():
        needle = struct.pack("<I", value)
        pos = data.find(needle)
        while pos >= 0:
            if any(begin <= pos < end for begin, end in text):
                in_text.setdefault(name, pos)
            else:
                elsewhere.setdefault(name, pos)
            pos = data.find(needle, pos + 1)
    return in_text, elsewhere


# ---- address database ----

def read_address_db(path: Path) -> tuple[dict[int, int], dict[int, str]]:
    """Returns {hash: segment} and {hash: secondary hash} from cyberpunk2077_addresses.json."""
    try:
        with path.open("r", encoding="utf-8") as handle:
            doc = json.load(handle)
    except (OSError, ValueError) as exc:
        fail_usage(f"cannot read {path}: {exc}")
    result: dict[int, int] = {}
    secondary: dict[int, str] = {}
    for entry in doc.get("Addresses", []):
        try:
            segment = int(str(entry["offset"]).split(":", 1)[0], 16)
            result[int(entry["hash"])] = segment
            secondary[int(entry["hash"])] = str(entry.get("secondary hash", "")).lower()
        except (KeyError, ValueError):
            continue
    if not result:
        fail_usage(f"no addresses in {path}")
    return result, secondary


# ---- plugin lists ----

def read_own(path: Path) -> dict[str, tuple[int, str]]:
    """Parses the BSN_OWN_HASHES X-macro: {name: (hash, kind)}."""
    text = path.read_text(encoding="utf-8")
    match = re.search(r"#define\s+BSN_OWN_HASHES\(X\)((?:[^\n]*\\\n)*[^\n]*)", text)
    if not match:
        fail_usage(f"BSN_OWN_HASHES not found in {path}")
    entries = re.findall(r"X\(\s*(\w+)\s*,\s*(0x[0-9A-Fa-f]+|\d+)\s*,\s*(Func|Ptr|Vtbl)\s*\)", match.group(1))
    return {name: (int(value, 0), kind) for name, value, kind in entries}


def read_radio(path: Path) -> dict[str, tuple[int, str, str]]:
    """Parses the BSN_RADIO_HASHES X-macro: {name: (hash, kind, decorated name)}."""
    text = path.read_text(encoding="utf-8")
    match = re.search(r"#define\s+BSN_RADIO_HASHES\(X\)((?:[^\n]*\\\n)*[^\n]*)", text)
    if not match:
        return {}
    body = match.group(1).replace("\\\n", " ")
    entries = re.findall(
        r'X\(\s*(\w+)\s*,\s*(0x[0-9A-Fa-f]+|\d+)\s*,\s*(Func|Ptr|Vtbl)\s*,\s*"([^"]+)"\s*\)', body)
    return {name: (int(value, 0), kind, decorated) for name, value, kind, decorated in entries}


def read_lists(path: Path) -> dict[str, dict[str, str]]:
    """Parses the BSN_LOADER_HASHES / BSN_VTABLE_ROUTES / BSN_STUB_ROUTES X-macros."""
    text = path.read_text(encoding="utf-8")
    lists: dict[str, dict[str, str]] = {}
    for key, macro in (("loader", "BSN_LOADER_HASHES"), ("vtable", "BSN_VTABLE_ROUTES"), ("stub", "BSN_STUB_ROUTES")):
        match = re.search(rf"#define\s+{macro}\(X\)((?:[^\n]*\\\n)*[^\n]*)", text)
        if not match:
            fail_usage(f"{macro} not found in {path}")
        entries = re.findall(r"X\(\s*(\w+)\s*(?:,\s*(\w+)\s*)?\)", match.group(1))
        lists[key] = {name: arg for name, arg in entries}
    return lists


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dll", type=Path, default=DEFAULT_DLL,
                        help="plugin DLL (default: the built BreachSolverNative.dll)")
    parser.add_argument("--sdk-include", type=Path, required=True,
                        help="RED4ext.SDK include folder the DLL was built with")
    parser.add_argument("--addresses", type=Path, help="cyberpunk2077_addresses.json (default: <game>/bin/x64/...)")
    parser.add_argument("--game-dir", type=Path, default=os.environ.get("CP2077_GAME_DIR") or None,
                        help="game folder (default: env CP2077_GAME_DIR)")
    parser.add_argument("--lists", type=Path, default=DEFAULT_LISTS, help="Addresses.hpp with the resolver lists")
    parser.add_argument("--report-only", action="store_true", help="no lists: only report (any plugin DLL)")
    args = parser.parse_args()

    addresses = args.addresses
    if addresses is None:
        if not args.game_dir:
            fail_usage("pass --addresses or --game-dir (or set CP2077_GAME_DIR)")
        addresses = Path(args.game_dir) / "bin" / "x64" / "cyberpunk2077_addresses.json"
    if not addresses.is_file():
        fail_usage(f"address database not found: {addresses}")
    if not args.dll.is_file():
        fail_usage(f"DLL not found: {args.dll}")

    hashes, kinds = read_sdk(args.sdk_include)
    data, sections = read_pe_sections(args.dll)
    in_text, elsewhere = find_hashes(data, sections, hashes)
    db, secondary = read_address_db(addresses)

    print(f"address check: {args.dll.name}")
    print(f"  SDK: {len(hashes)} hash constants; database: {len(db)} addresses ({addresses.name})")
    print(f"  DLL code references {len(in_text)} SDK hashes")

    def db_state(name: str) -> str:
        value = hashes[name]
        if value not in db:
            return "MISSING"
        segment = db[value]
        kind = kinds.get(name, "?")
        if kind == "Func" and segment != 1:
            return f"WRONG SECTION ({SEGMENT_NAMES.get(segment, segment)} for a function)"
        if kind == "Vtbl" and segment == 1:
            return "WRONG SECTION (.text for a vtable)"
        return "ok"

    errors: list[str] = []
    if args.report_only:
        for name in sorted(in_text):
            state = db_state(name)
            mark = "  " if state == "ok" else "!!"
            print(f"  {mark} {name:<40} {hashes[name]:>10}  {kinds.get(name, '?'):<4}  {state}")
            if state != "ok":
                errors.append(name)
        print(f"  result: {len(in_text) - len(errors)} found, {len(errors)} missing or wrong")
        return 1 if errors else 0

    lists = read_lists(args.lists)
    loader, vtable, stub = lists["loader"], lists["vtable"], lists["stub"]
    for group in (loader, vtable, stub):
        for name in group:
            if name not in hashes:
                errors.append(f"{name}: listed in {args.lists.name} but not an SDK hash")

    for name in sorted(in_text):
        if name in loader:
            continue
        if name in vtable:
            print(f"     {name:<40} served from the game's class vtable (slot {vtable[name]}); DB: {db_state(name)}")
        elif name in stub:
            print(f"     {name:<40} served by a fail-soft stub; DB: {db_state(name)}")
        else:
            errors.append(f"{name} ({hashes[name]}): used by the DLL but not listed in {args.lists.name}; "
                          f"DB: {db_state(name)}")

    checked = 0
    for name, kind in loader.items():
        if name not in hashes:
            continue
        checked += 1
        state = db_state(name)
        sdk_kind = kinds.get(name)
        if sdk_kind and kind != sdk_kind:
            errors.append(f"{name}: listed as {kind}, the SDK uses it as {sdk_kind}")
        if state != "ok":
            errors.append(f"{name} ({hashes[name]}): {state} in the address database")
        if name not in in_text:
            print(f"  note: {name} is listed but not referenced by the DLL's code (still checked)")

    found = sum(1 for name in loader if name in hashes and db_state(name) == "ok")
    print(f"  LOADER hashes (asked from RED4ext): {found}/{checked} present in the address database")

    own = read_own(args.lists)
    own_ok = 0
    wanted = {"Func": (1,), "Vtbl": (2,), "Ptr": (2, 3)}
    for name, (value, kind) in own.items():
        if name in hashes and hashes[name] != value:
            errors.append(f"{name}: OWN value {value} differs from the SDK constant {hashes[name]}")
        segment = db.get(value)
        if segment is None:
            errors.append(f"{name} ({value}): OWN hash MISSING in the address database")
        elif segment not in wanted[kind]:
            errors.append(f"{name} ({value}): OWN {kind} in {SEGMENT_NAMES.get(segment, segment)}")
        else:
            own_ok += 1
    print(f"  OWN hashes (game addresses used directly): {own_ok}/{len(own)} present in the right section")

    radio = read_radio(args.lists)
    radio_ok = 0
    for name, (value, kind, decorated) in radio.items():
        segment = db.get(value)
        if segment is None:
            errors.append(f"{name} ({value}): RADIO hash MISSING in the address database")
        elif segment not in wanted[kind]:
            errors.append(f"{name} ({value}): RADIO {kind} in {SEGMENT_NAMES.get(segment, segment)}")
        elif secondary.get(value) != hashlib.sha256(decorated.encode("ascii")).hexdigest():
            errors.append(f"{name} ({value}): the database entry is not {decorated} (secondary hash differs)")
        else:
            radio_ok += 1
    print(f"  RADIO hashes (Wwise, optional at runtime): {radio_ok}/{len(radio)} present, signature-checked")
    print(f"  VTABLE routes used: {sum(1 for n in in_text if n in vtable)}, STUB routes used: "
          f"{sum(1 for n in in_text if n in stub)}")
    if errors:
        for error in errors:
            print(f"  FAIL {error}")
        print("  result: FAILED")
        return 1
    print("  result: OK (every hash the DLL can request is served)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
