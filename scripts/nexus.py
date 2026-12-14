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
  python scripts/nexus.py updates [--game-dir DIR] [--vortex-export FILE] [--json] [--offline]
                                                   installed vs. latest versions (no API key needed, see below)
  Options: --game <domain> (default cyberpunk2077), --raw (full JSON)

updates (read-only; never changes game, Vortex or mod files):
  Installed mods come from (1) <game dir>/vortex.deployment.json, which Vortex writes on deploy: every deployed mod
  with its staging folder name (name, version, for Nexus downloads the mod id), (2) an optional --vortex-export FILE
  (JSON list of {"name", "version", "modId"} objects, for mods whose staging name has no version), and (3) a scan of
  bin/x64/plugins/cyber_engine_tweaks/mods, red4ext/plugins, r6/scripts and archive/pc/mod for folders/archives that
  Vortex did not deploy (listed as "unmanaged", version only if a CET init.lua declares one).
  Vortex's own state (%APPDATA%/Vortex/state.v2) is a snappy-compressed LevelDB and is not parsed.
  Latest versions: Nexus GraphQL v2 (no key; by mod id if known, otherwise by exact name match) and, for the
  frameworks (RED4ext, ArchiveXL, TweakXL, Codeware, redscript, Mod Settings, Input Loader), the newest non-prerelease
  GitHub release. For those frameworks the installed DLL's product version and file date are checked too: a CI/beta
  build reports the final's version number, so "pre-release/CI build ... final available" is flagged when the product
  version carries a CI hash or a beta/rc marker. With equal version numbers, a DLL dated more than a day before the
  release gives the hint "check build" (only a hint: finals are often built days before release and Vortex keeps the
  zip's file dates). The game dir comes from --game-dir or the environment variable CP2077_GAME_DIR.
"""
from __future__ import annotations

import argparse
import calendar
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request

API = "https://api.nexusmods.com/v1"
APP_NAME = "cp2077-modding-tools"
APP_VERSION = "0.1.1"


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


# ---------------------------------------------------------------------------------------------------------------
# updates: installed vs. latest versions
# ---------------------------------------------------------------------------------------------------------------

GRAPHQL = "https://api.nexusmods.com/v2/graphql"
GAME_IDS = {"cyberpunk2077": 3333}
# normalized name -> GitHub repo with the official releases (frameworks often run CI/beta builds)
FRAMEWORKS = {
    "red4ext": "WopsS/RED4ext",
    "archivexl": "psiberx/cp2077-archive-xl",
    "tweakxl": "psiberx/cp2077-tweak-xl",
    "codeware": "psiberx/cp2077-codeware",
    "redscript": "jac3km4/redscript",
    "modsettings": "jackhumbert/mod_settings",
    "inputloader": "jackhumbert/cyberpunk2077-input-loader",
}
# normalized framework name -> plugin DLL (relative to the game dir) whose build is checked
FRAMEWORK_DLLS = {
    "red4ext": "red4ext/RED4ext.dll",
    "archivexl": "red4ext/plugins/ArchiveXL/ArchiveXL.dll",
    "tweakxl": "red4ext/plugins/TweakXL/TweakXL.dll",
    "codeware": "red4ext/plugins/Codeware/Codeware.dll",
    "modsettings": "red4ext/plugins/mod_settings/mod_settings.dll",
    "inputloader": "red4ext/plugins/input_loader/input_loader.dll",
}
# normalized name -> (major.minor line to stay on, reason); newer releases are reported as held, not as updates
HOLDS = {
    "redscript": ("0.5", "Codeware/Mod Settings still need redscript 0.5.x (jac3km4/redscript#231)"),
}


def _norm(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", name.lower())


def _http_json(url: str, payload: dict | None = None, headers: dict | None = None) -> object:
    """GET (or POST JSON when payload is given) and decode JSON. Tests replace this function."""
    h = {"Accept": "application/json", "User-Agent": f"{APP_NAME}/{APP_VERSION}", **(headers or {})}
    data = None
    if payload is not None:
        data = json.dumps(payload).encode()
        h["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, headers=h)
    with urllib.request.urlopen(req, timeout=30) as resp:
        return json.load(resp)


def parse_staging_name(src: str) -> dict:
    """Split a Vortex staging folder name into name / version / nexus mod id / build."""
    base = re.sub(r"\.artifact$", "", src)
    # Current Vortex: <name> <modId> <version> <ISO time with dashes> <hash>. The mod id is the integer field right
    # before the version field and the time; the name may itself contain digits, versions and dashes (greedy).
    m = re.match(r"^(?P<n>.+) (?P<id>\d+) (?P<v>\S+) (?P<t>\d{4}-\d\d-\d\dT[\d-]+Z?) (?P<h>\S+)$", base)
    if m:
        return {"name": m["n"].strip(), "version": m["v"], "modId": int(m["id"]), "build": None}
    # Older Vortex, Nexus download: <name>-<modId>-<version parts joined by '-'>-<unix time>
    m = re.match(r"^(?P<n>.+?)-(?P<id>\d+)-(?P<v>\d+(?:-\d+)*)-(?P<t>\d{9,11})$", base)
    if m:
        return {"name": m["n"], "version": m["v"].replace("-", "."), "modId": int(m["id"]), "build": None}
    base = re.sub(r"[-_](windows|win64|x64)$", "", base, flags=re.I)
    m = re.match(r"^(?P<n>.+?)[-_ ]v?(?P<v>\d+(?:\.\d+)+)(?:[-_ ](?P<r>.+))?$", base)
    if m:
        build = re.search(r"([0-9a-f]{7,40})$", m["r"] or "")
        return {"name": m["n"], "version": m["v"], "modId": None, "build": build[1] if build else None}
    m = re.match(r"^(?P<n>.+?)[-_](?:release|nightly|ci|beta)[-_](?P<h>[0-9a-f]{7,40})$", base)
    if m:  # CI build without a version number
        return {"name": m["n"], "version": None, "modId": None, "build": m["h"]}
    return {"name": base, "version": None, "modId": None, "build": None}


def pe_product_version(path: str) -> str | None:
    """ProductVersion string of a Windows DLL, read from its version resource (UTF-16 key, no ctypes needed)."""
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return None
    key = "ProductVersion".encode("utf-16-le") + b"\0\0"
    i = data.find(key)
    if i < 0:
        return None
    i += len(key)
    i = (i + 3) & ~3  # the value is DWORD aligned
    out = bytearray()
    while i + 1 < len(data) and data[i:i + 2] != b"\0\0" and len(out) < 400:
        out += data[i:i + 2]
        i += 2
    try:
        return out.decode("utf-16-le").strip() or None
    except UnicodeDecodeError:
        return None


def build_flag(product: str | None, dll_time: float | None, release_time: float | None) -> str | None:
    """Text when the installed framework DLL looks like a CI/beta build although the version number matches."""
    if product and re.search(r"\+[\w.]*[0-9a-f]{7,40}|-(beta|rc|alpha|dev|nightly)", product, re.I):
        return f"pre-release/CI build ({product}), final available"
    # Only a hint: finals are often built days before they are published, and Vortex keeps the zip's file dates
    # (TweakXL 1.13.0 final: DLL 2026-12-11, release 2026-12-14). Shown only when the version numbers match.
    if dll_time and release_time and release_time - dll_time > 86400:
        days = int((release_time - dll_time) // 86400)
        return (f"check build: DLL dated {days} day(s) before the release; betas report the final's version, "
                "compare the file hash with the release zip")
    return None


def _iso_time(s: str | None) -> float | None:
    if not s:
        return None
    try:
        return calendar.timegm(time.strptime(s[:19], "%Y-%m-%dT%H:%M:%S"))
    except ValueError:
        return None


def _vkey(v: str | None) -> tuple | None:
    if not v:
        return None
    nums = re.findall(r"\d+", v.split("+")[0].split("-")[0])
    return tuple(int(n) for n in nums) if nums else None


def compare(installed: str | None, latest: str | None) -> int | None:
    """-1 installed older, 0 same, 1 installed newer, None when not comparable."""
    a, b = _vkey(installed), _vkey(latest)
    if a is None or b is None:
        return None
    n = max(len(a), len(b))
    a, b = a + (0,) * (n - len(a)), b + (0,) * (n - len(b))
    return (a > b) - (a < b)


def read_deployment(game_dir: str) -> tuple[list[dict], set[str]]:
    """Mods deployed by Vortex: (items, deployed relative paths, lower-cased, forward slashes)."""
    p = os.path.join(game_dir, "vortex.deployment.json")
    if not os.path.isfile(p):
        return [], set()
    with open(p, encoding="utf-8") as f:
        d = json.load(f)
    items: dict[str, dict] = {}
    paths: set[str] = set()
    for e in d.get("files", []):
        paths.add(e["relPath"].replace("\\", "/").lower())
        src = e.get("source")
        if src and src not in items:
            items[src] = {**parse_staging_name(src), "origin": "vortex", "source": src}
    return list(items.values()), paths


def read_export(path: str) -> list[dict]:
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return [{"name": e["name"], "version": e.get("version"), "modId": e.get("modId"), "build": None,
             "origin": "export", "source": e["name"]} for e in data]


def _lua_version(folder: str) -> str | None:
    try:
        with open(os.path.join(folder, "init.lua"), encoding="utf-8", errors="replace") as f:
            m = re.search(r"version\s*=\s*[\"']v?(\d+(?:\.\d+)+)[\"']", f.read(20000), re.I)
        return m[1] if m else None
    except OSError:
        return None


def _own_mods(game_dir: str) -> dict[str, str]:
    """Paths deployed by scripts/deploy-mod.ps1 (manifests in <game>/.cp2077-modding/) -> mod name."""
    out: dict[str, str] = {}
    base = os.path.join(game_dir, ".cp2077-modding")
    if not os.path.isdir(base):
        return out
    for fn in sorted(os.listdir(base)):
        if not fn.endswith(".txt") or fn.endswith(".dirs.txt"):
            continue
        try:
            with open(os.path.join(base, fn), encoding="utf-8-sig", errors="replace") as f:
                for line in f:
                    rel = line.strip().replace("\\", "/").lower()
                    if rel:
                        out[rel] = fn[:-4]
        except OSError:
            continue
    return out


def _only_vortex_markers(folder: str) -> bool:
    """True for a folder Vortex left behind after uninstalling (nothing but its marker files)."""
    for _root, _dirs, files in os.walk(folder):
        if any(not f.startswith("__folder_managed_by_vortex") for f in files):
            return False
    return True


def scan_game_dir(game_dir: str, deployed: set[str]) -> list[dict]:
    """Folders/archives in the mod locations that Vortex did not deploy."""
    own = _own_mods(game_dir)
    roots = [("bin/x64/plugins/cyber_engine_tweaks/mods", "CET", True), ("red4ext/plugins", "RED4ext", True),
             ("r6/scripts", "redscript", True), ("archive/pc/mod", "archive", False)]
    out = []
    for rel, kind, want_dir in roots:
        base = os.path.join(game_dir, *rel.split("/"))
        if not os.path.isdir(base):
            continue
        for entry in sorted(os.listdir(base)):
            full = os.path.join(base, entry)
            if want_dir != os.path.isdir(full) or entry.startswith("__"):
                continue
            prefix = f"{rel}/{entry}".lower()
            if any(d == prefix or d.startswith(prefix + "/") for d in deployed):
                continue
            if os.path.isdir(full) and _only_vortex_markers(full):
                continue
            owner = next((m for p, m in own.items() if p == prefix or p.startswith(prefix + "/")), None)
            ver = _lua_version(full) if kind == "CET" else None
            out.append({"name": entry, "version": ver, "modId": None, "build": None,
                        "origin": "own" if owner else "folder",
                        "source": f"{kind}: {rel}/{entry}" + (f" (deploy-mod: {owner})" if owner else "")})
    return out


def github_latest(repo: str) -> dict | None:
    """Newest non-prerelease, non-draft release (unauthenticated API, `gh` as fallback)."""
    try:
        rels = _http_json(f"https://api.github.com/repos/{repo}/releases?per_page=15")
    except (urllib.error.URLError, OSError, ValueError):
        gh = shutil.which("gh")
        if not gh:
            return None
        try:
            rels = json.loads(subprocess.run([gh, "api", f"repos/{repo}/releases?per_page=15"], capture_output=True,
                                             text=True, timeout=30, check=True).stdout)
        except (subprocess.SubprocessError, OSError, ValueError):
            return None
    for r in rels:
        if not r.get("prerelease") and not r.get("draft"):
            return {"version": str(r.get("tag_name", "")).lstrip("v"), "url": r.get("html_url"),
                    "published": _iso_time(r.get("published_at"))}
    return None


def _gql(query: str) -> dict:
    r = _http_json(GRAPHQL, {"query": query})
    if r.get("errors"):
        raise NexusError(r["errors"][0].get("message", "GraphQL error"))
    return r["data"]


def nexus_by_ids(game: str, ids: list[int]) -> dict[int, dict]:
    if not ids:
        return {}
    out: dict[int, dict] = {}
    for k in range(0, len(ids), 10):  # chunks: a long id list silently returns only part of the mods
        spec = ",".join(f"{{gameId:{GAME_IDS[game]},modId:{int(i)}}}" for i in ids[k:k + 10])
        nodes = _gql(f"query{{legacyMods(ids:[{spec}]){{nodes{{modId name version updatedAt}}}}}}")["legacyMods"]["nodes"]
        out.update({n["modId"]: n for n in nodes})
    return out


def nexus_by_name(game: str, name: str) -> dict | None:
    """Exact (normalized) name match only; fuzzy results are ignored rather than guessed."""
    q = re.sub(r"[\\\"_]", " ", name)
    nodes = _gql(f'query{{mods(filter:{{gameDomainName:[{{value:"{game}"}}],nameStemmed:[{{value:"{q}",op:MATCHES}}]}},'
                 f'count:10){{nodes{{modId name version updatedAt}}}}}}')["mods"]["nodes"]
    want = _norm(name)
    for n in nodes:
        if _norm(n["name"]) == want:
            return n
    return None


def _status(row: dict, is_framework: bool) -> str:
    c = compare(row["installed"], row["latest"])
    if c is None:
        # CI/beta builds carry no comparable version; whether the official release is newer is unknown
        return "CI build (compare with the official release)" if is_framework and row["build"] else "installed version unknown"
    hold = HOLDS.get(_norm(row["name"]))
    if c < 0 and hold and (row["installed"] or "").startswith(hold[0] + "."):
        return f"held on {hold[0]}.x: {hold[1]}"
    if c < 0:
        return "update available"
    return "up to date" if c == 0 else "up to date (ahead of release)"


def check_updates(items: list[dict], game: str, offline: bool = False, game_dir: str | None = None) -> list[dict]:
    rows = []
    id_lookup: dict[int, dict] = {}
    if not offline:
        try:
            id_lookup = nexus_by_ids(game, sorted({i["modId"] for i in items if i.get("modId")}))
        except (NexusError, urllib.error.URLError, OSError, ValueError) as e:
            print(f"warning: Nexus id lookup failed: {e}", file=sys.stderr)
    for it in items:
        row = {"name": it["name"], "installed": it.get("version"), "build": it.get("build"), "latest": None,
               "latest_source": None, "status": {"folder": "unmanaged", "own": "own mod (deploy-mod)"}.get(it["origin"], "unknown"),
               "origin": it["origin"], "source": it["source"], "url": None}
        rows.append(row)
        if offline or it["origin"] in ("folder", "own"):
            continue
        repo = FRAMEWORKS.get(_norm(it["name"]))
        try:
            if repo:
                latest = github_latest(repo)
                if latest:
                    row.update(latest=latest["version"], latest_source="github", url=latest["url"])
                    dll = FRAMEWORK_DLLS.get(_norm(it["name"]))
                    if game_dir and dll and os.path.isfile(os.path.join(game_dir, dll)):
                        full = os.path.join(game_dir, *dll.split("/"))
                        row["product_version"] = pe_product_version(full)
                        row["_flag"] = build_flag(row["product_version"], os.path.getmtime(full), latest.get("published"))
            if not row["latest"]:
                n = id_lookup.get(it["modId"]) if it.get("modId") else None
                if n is None and not repo:
                    n = nexus_by_name(game, it["name"])
                if n:
                    row.update(latest=n["version"], latest_source="nexus",
                               url=f"https://www.nexusmods.com/{game}/mods/{n['modId']}")
        except (NexusError, urllib.error.URLError, OSError, ValueError) as e:
            row["status"] = f"lookup failed ({e})"
            continue
        row["status"] = _status(row, bool(repo)) if row["latest"] else "no match"
        flag = row.pop("_flag", None)
        if flag and flag.startswith("check build:") and row["status"] != "up to date":
            flag = None  # the date hint only matters when the version numbers match
        if flag and row["status"] in ("up to date", "up to date (ahead of release)", "update available"):
            row["status"] = flag if row["status"] != "update available" else f"update available; {flag}"
    return rows


def format_table(rows: list[dict]) -> str:
    cols = [("Mod", lambda r: r["name"]),
            ("Installed", lambda r: r["installed"] or (f"build {r['build']}" if r["build"] else "-")),
            ("Latest", lambda r: (r["latest"] + f" ({r['latest_source']})") if r["latest"] else "-"),
            ("Status", lambda r: r["status"]), ("Source", lambda r: r["source"])]
    cells = [[c[0] for c in cols]] + [[c[1](r) for c in cols] for r in rows]
    w = [max(len(row[i]) for row in cells) for i in range(len(cols))]
    return "\n".join("  ".join(v.ljust(w[i]) for i, v in enumerate(row)).rstrip() for row in cells)


def run_updates(game_dir: str | None, game: str, export: str | None, offline: bool) -> list[dict]:
    if not game_dir or not os.path.isdir(game_dir):
        raise NexusError("game dir not found: pass --game-dir or set CP2077_GAME_DIR")
    items, deployed = read_deployment(game_dir)
    if export:
        known = {_norm(i["name"]) for i in items}
        items += [e for e in read_export(export) if _norm(e["name"]) not in known]
    items += scan_game_dir(game_dir, deployed)
    return check_updates(items, game, offline, game_dir)


def main(argv: list[str]) -> int:
    # Windows consoles default to a legacy code page; mod names/changelogs contain Unicode.
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("command", choices=["validate", "mod", "files", "changelog", "summary", "updates"])
    p.add_argument("ids", nargs="*", type=int)
    p.add_argument("--game", default="cyberpunk2077")
    p.add_argument("--raw", action="store_true")
    p.add_argument("--game-dir", default=os.environ.get("CP2077_GAME_DIR"))
    p.add_argument("--vortex-export")
    p.add_argument("--json", action="store_true")
    p.add_argument("--offline", action="store_true", help="updates: list installed only, no network")
    a = p.parse_args(argv)

    try:
        if a.command == "updates":
            rows = run_updates(a.game_dir, a.game, a.vortex_export, a.offline)
            print(json.dumps(rows, indent=2, ensure_ascii=False) if a.json else format_table(rows))
            return 0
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
