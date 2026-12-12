#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""List or change Cyberpunk 2077 settings in UserSettings.json (game must be closed).

Usage:
  python scripts/usersettings.py list [group-filter,...]          e.g. list /graphics,/video,/audio
  python scripts/usersettings.py set group/name=value ... [--write] dry run unless --write
  Option: --file <path> (default: %LOCALAPPDATA%\\CD Projekt Red\\Cyberpunk 2077\\UserSettings.json)

Values are checked against the option's type, range and allowed values. Options that are dynamic lists without a
stored value list (DLSS mode, frame generation, HDR mode, presets, ...) are filled by the game at runtime: set those
in the game menu, not here. Make a backup before writing.
"""
from __future__ import annotations

import json
import os
import sys

DEFAULT = os.path.join(os.environ.get("LOCALAPPDATA", ""), "CD Projekt Red", "Cyberpunk 2077", "UserSettings.json")


def load(path: str) -> dict:
    with open(path, encoding="utf-8-sig") as f:
        return json.load(f)


def cmd_list(d: dict, filters: list[str]) -> None:
    print("version", d.get("version"))
    for g in d["data"]:
        if filters and not any(k in g["group_name"] for k in filters):
            continue
        print("##", g["group_name"])
        for o in g["options"]:
            extra = ""
            if "values" in o:
                extra = " {" + ",".join(map(str, o["values"])) + "}"
            elif "min_value" in o:
                extra = f" [{o.get('min_value')}..{o.get('max_value')}]"
            elif o.get("is_dynamic"):
                extra = " (dynamic: set in game)"
            print(f"  {o['name']}={o.get('value')}{extra}")


def cmd_set(d: dict, assignments: list[str]) -> bool:
    idx = {(g["group_name"], o["name"]): o for g in d["data"] for o in g["options"]}
    ok = True
    for a in assignments:
        key, val = a.split("=", 1)
        group, name = key.rsplit("/", 1)
        o = idx.get(("/" + group.strip("/"), name))
        if o is None:
            print("MISSING", key)
            ok = False
            continue
        t = o["type"]
        new: object
        if t == "bool":
            new = val.lower() == "true"
        elif t in ("int", "int_list"):
            new = int(val)
        elif t == "float":
            new = float(val)
        else:
            new = val
        if "min_value" in o and not (o["min_value"] <= new <= o["max_value"]):
            print("OUT OF RANGE", key, new)
            ok = False
            continue
        if "values" in o:
            if new not in o["values"]:
                print("NOT ALLOWED", key, new, o["values"])
                ok = False
                continue
            if "index" in o:
                o["index"] = o["values"].index(new)
        elif o.get("is_dynamic"):
            print("DYNAMIC LIST, set it in the game:", key)
            ok = False
            continue
        print(f"{key}: {o.get('value')!r} -> {new!r}")
        o["value"] = new
    return ok


def main(argv: list[str]) -> int:
    path = DEFAULT
    if "--file" in argv:
        i = argv.index("--file")
        path = argv[i + 1]
        del argv[i : i + 2]
    write = "--write" in argv
    argv = [a for a in argv if a != "--write"]
    if not argv or argv[0] not in ("list", "set"):
        print(__doc__)
        return 2
    d = load(path)
    if argv[0] == "list":
        cmd_list(d, argv[1].split(",") if len(argv) > 1 else [])
        return 0
    ok = cmd_set(d, argv[1:])
    if write and ok:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(d, f, indent=4, ensure_ascii=False)
        print("written")
    elif write:
        print("not written (errors above)")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
