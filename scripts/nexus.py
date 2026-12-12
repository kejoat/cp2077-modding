#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Read-only Nexus Mods API v1 client for Cyberpunk 2077 mods (stdlib only).

The API key comes from the environment variable NEXUS_API_KEY (personal key: nexusmods.com > Site preferences >
API Keys). This script never prints the key.

Usage:
  python scripts/nexus.py validate                 check the key (prints user name / premium flag only)
  python scripts/nexus.py mod <id> [<id> ...]      mod info (name, version, updated, status, author, summary)
  python scripts/nexus.py files <id>               file list (main/optional/old versions)
  python scripts/nexus.py changelog <id>           changelogs per version
  python scripts/nexus.py summary <id> [<id> ...]  one compact JSON line per mod (for reviews)
  Options: --game <domain> (default cyberpunk2077), --raw (full JSON)
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request

API = "https://api.nexusmods.com/v1"
APP_NAME = "cp2077-modding-tools"
APP_VERSION = "0.1.0"


class NexusError(RuntimeError):
    pass

def _load_local_env() -> None:
    p = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), ".env")
    if os.path.exists(p):
        for line in open(p, encoding="utf-8"):
            k, _, v = line.strip().partition("=")
            k, v = k.strip(), v.strip().strip('"').strip("'")
            if k == "NEXUS_API_KEY" and v and not os.environ.get(k):
                os.environ[k] = v

def _key() -> str:
    _load_local_env()
    key = os.environ.get("NEXUS_API_KEY", "").strip()
    if not key:
        raise NexusError("NEXUS_API_KEY is not set in the environment (see .env.example).")
    return key


def get(path: str) -> object:
    req = urllib.request.Request(
        f"{API}/{path}",
        headers={
            "apikey": _key(),
            "Accept": "application/json",
            "Application-Name": APP_NAME,
            "Application-Version": APP_VERSION,
            "User-Agent": f"{APP_NAME}/{APP_VERSION}",
        },
    )
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                remaining = resp.headers.get("X-RL-Daily-Remaining")
                if remaining is not None and int(remaining) < 50:
                    print(f"warning: only {remaining} API requests left today", file=sys.stderr)
                return json.load(resp)
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < 2:
                time.sleep(5 * (attempt + 1))
                continue
            if e.code == 404:
                raise NexusError(f"not found: {path}") from None
            if e.code in (401, 403):
                raise NexusError(f"HTTP {e.code}: key invalid or no access ({path})") from None
            raise NexusError(f"HTTP {e.code} for {path}") from None
    raise NexusError(f"rate limited: {path}")


def summarize(game: str, mod_id: int) -> dict:
    try:
        m = get(f"games/{game}/mods/{mod_id}.json")
    except NexusError as e:
        return {"id": mod_id, "error": str(e)}
    updated = m.get("updated_timestamp")
    return {
        "id": mod_id,
        "name": m.get("name"),
        "version": m.get("version"),
        "status": m.get("status"),  # published / hidden / removed / wastebinned / ...
        "available": m.get("available"),
        "author": m.get("author"),
        "updated": time.strftime("%Y-%m-%d", time.gmtime(updated)) if updated else None,
        "endorsements": m.get("endorsement_count"),
        "summary": m.get("summary"),
        "url": f"https://www.nexusmods.com/{game}/mods/{mod_id}",
    }


def main(argv: list[str]) -> int:
    # Windows consoles default to a legacy code page; mod names/changelogs contain Unicode.
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("command", choices=["validate", "mod", "files", "changelog", "summary"])
    p.add_argument("ids", nargs="*", type=int)
    p.add_argument("--game", default="cyberpunk2077")
    p.add_argument("--raw", action="store_true")
    a = p.parse_args(argv)

    try:
        if a.command == "validate":
            u = get("users/validate.json")
            print(json.dumps({"name": u.get("name"), "is_premium": u.get("is_premium")}))
            return 0
        if not a.ids:
            p.error("mod id(s) required")
        for mod_id in a.ids:
            if a.command == "summary" or (a.command == "mod" and not a.raw):
                print(json.dumps(summarize(a.game, mod_id), ensure_ascii=False))
            elif a.command == "mod":
                print(json.dumps(get(f"games/{a.game}/mods/{mod_id}.json"), indent=2, ensure_ascii=False))
            elif a.command == "files":
                data = get(f"games/{a.game}/mods/{mod_id}/files.json")
                if a.raw:
                    print(json.dumps(data, indent=2, ensure_ascii=False))
                else:
                    for f in data.get("files", []):
                        ts = time.strftime("%Y-%m-%d", time.gmtime(f.get("uploaded_timestamp", 0)))
                        print(f"{f.get('category_name') or '-':<12} {f.get('version') or '-':<12} {ts}  {f.get('name')}")
            elif a.command == "changelog":
                print(json.dumps(get(f"games/{a.game}/mods/{mod_id}/changelogs.json"), indent=2, ensure_ascii=False))
    except NexusError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
