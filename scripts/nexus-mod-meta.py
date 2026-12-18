#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Compare and apply the Nexus page summary (and optionally the name) of our mods (stdlib only).

Reads `nexus_name` and `summary` per mod from .github/nexus-mods.json. The API key comes from scripts/nexus.py (_key(): environment
NEXUS_API_KEY or the owner's local loader; needed for --apply). Dry run by default: shows current vs. new values per mod, using
public read endpoints (v3 GET for the name, GraphQL v2 for the summary).

Usage:
  python scripts/nexus-mod-meta.py [<mod> ...]                 dry run (all mods when none are given)
  python scripts/nexus-mod-meta.py --apply [<mod> ...]         PATCH /v3/mods/{uid}, then read back and verify
  python scripts/nexus-mod-meta.py --apply --with-name ...     also send `name` (the v3 editMod schema has only
                                                               summary and description: the API may reject it)
Exit code 1 when a mod failed or a read-back does not match.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG = ROOT / ".github" / "nexus-mods.json"
UA = "cp2077-modding-nexus-mod-meta/1.0"
DOMAIN = "cyberpunk2077"


def http(method: str, url: str, body: dict | None = None, key: str | None = None) -> tuple[int, str]:
    headers = {"User-Agent": UA, "Accept": "application/json"}
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if key:
        headers["apikey"] = key
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")


def uid(game_id: int, mod_id: int) -> int:
    return (game_id << 32) | mod_id


def read_name(mod_id: int) -> str | None:
    status, text = http("GET", f"https://api.nexusmods.com/v3/games/{DOMAIN}/mods/{mod_id}")
    if status != 200:
        return None
    return (json.loads(text).get("data") or {}).get("name")


def read_summary(mod_id: int) -> str | None:
    q = "query { mod(modId: %d, gameId: 3333) { name summary } }" % mod_id
    status, text = http("POST", "https://api.nexusmods.com/v2/graphql", {"query": q})
    if status != 200:
        return None
    mod = (json.loads(text).get("data") or {}).get("mod") or {}
    return mod.get("summary")


NAME_RE = re.compile(r"^[a-zA-Z0-9 _'().-]+$")  # Nexus API name pattern


def norm(s: str | None) -> str:
    return " ".join((s or "").split())


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("mods", nargs="*", help="mod keys from nexus-mods.json (default: all with a summary)")
    ap.add_argument("--apply", action="store_true", help="send the PATCH (default: dry run)")
    ap.add_argument("--with-name", action="store_true", help="also send nexus_name as `name` (unsupported by schema)")
    args = ap.parse_args()

    cfg = json.loads(CONFIG.read_text(encoding="utf-8"))
    game_id = cfg["game_id"]
    mods = cfg["mods"]
    keys = args.mods or [k for k, v in mods.items() if v.get("summary")]
    unknown = [k for k in keys if k not in mods]
    if unknown:
        print("unknown mod(s): " + ", ".join(unknown), file=sys.stderr)
        return 2

    api_key = ""
    if args.apply:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import nexus  # same folder; its _key() loads the local key setup

        try:
            api_key = nexus._key()
        except SystemExit as e:
            print(f"no API key available; nothing sent. {e}", file=sys.stderr)
            return 2

    failed = 0
    for k in keys:
        m = mods[k]
        mid = m["mod_id"]
        if not mid:
            print(f"== {k}: no Nexus page yet (mod_id null), skipped")
            continue
        new_name, new_sum = m.get("nexus_name"), m.get("summary")
        cur_name, cur_sum = read_name(mid), read_summary(mid)
        if new_name and not NAME_RE.match(new_name):
            print(f"== {k}: INVALID nexus_name {new_name!r} (allowed: letters, digits, space, _ ' ( ) . -)")
            failed += 1
            continue
        print(f"== {k} (mod {mid}, uid {uid(game_id, mid)})")
        print(f"  name    now: {cur_name!r}\n          new: {new_name!r}"
              + ("" if norm(cur_name) != norm(new_name) else "  (same)"))
        print(f"  summary now: {cur_sum!r}\n          new: {new_sum!r}"
              + ("" if norm(cur_sum) != norm(new_sum) else "  (same)"))
        if not args.apply:
            continue
        body: dict = {}
        if new_sum:
            body["summary"] = new_sum
        if args.with_name and new_name:
            body["name"] = new_name
        if not body:
            print("  nothing to send")
            continue
        status, text = http("PATCH", f"https://api.nexusmods.com/v3/mods/{uid(game_id, mid)}", body, api_key)
        if status != 204:
            print(f"  PATCH ERROR {status}: {text[:400]}")
            failed += 1
            continue
        got_sum, got_name = read_summary(mid), read_name(mid)
        ok = norm(got_sum) == norm(new_sum)
        if args.with_name:
            ok = ok and norm(got_name) == norm(new_name)
        print(f"  PATCH 204; read back summary={'ok' if norm(got_sum) == norm(new_sum) else 'MISMATCH ' + repr(got_sum)}"
              f", name={got_name!r}")
        failed += 0 if ok else 1
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
