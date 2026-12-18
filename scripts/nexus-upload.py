#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Upload a locally built zip to a mod's Nexus page, like the release workflow's Nexus-Mods/upload-action.

For mods CI cannot build (cpmodcore: native DLL), see docs/releasing.md. Steps, as in the action (v1.0.0-beta.11):
multipart upload session -> PUT parts -> complete -> finalise -> poll until available -> POST /mod-files/{file_id}/versions
(category main, archive_existing_file, update_mod_version) -> POST /mods/{uid}/changelogs. Then, unless --no-description,
scripts/nexus-description.ps1 <mod> -Send. Ids, display name and changelog come from scripts/release-info.ps1.

Dry run by default (prints the plan, sends nothing); --apply sends. The API key comes from nexus._key() (scripts/nexus.py).

  python scripts/nexus-upload.py --tag cpmodcore-v0.3.1 --file path/to/cpmodcore-0.3.1.zip [--apply]
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

API = os.environ.get("NEXUSMODS_API_BASE", "").strip() or "https://api.nexusmods.com/v3"
REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
import nexus  # noqa: E402


def api(key, path, method="GET", body=None):
    req = urllib.request.Request(
        API + path, method=method, data=None if body is None else json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "apikey": key, "User-Agent": "Nexus-Mods/upload-action"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raise SystemExit(f"{method} {path} failed: {e.code} {e.read().decode(errors='replace')}")


def release_info(tag, outdir):
    env = {k: v for k, v in os.environ.items() if k != "GITHUB_OUTPUT"}
    ps = subprocess.run(
        ["pwsh", "-NoProfile", "-File", str(REPO / "scripts" / "release-info.ps1"), "-Tag", tag, "-OutDir", outdir],
        capture_output=True, text=True, env=env)
    if ps.returncode != 0:
        raise SystemExit("release-info.ps1 failed:\n" + ps.stdout + ps.stderr)
    info = {}
    for line in ps.stdout.splitlines():
        m = re.match(r"^([a-z0-9_]+)=(.*)$", line)
        if m:
            info[m.group(1)] = m.group(2)
    info["changelog"] = Path(outdir, f"changelog-{info['mod']}.txt").read_text(encoding="utf-8").strip()
    return info


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--tag", required=True, help="<mod>-v<x.y.z>")
    ap.add_argument("--file", required=True, help="the zip to upload")
    ap.add_argument("--apply", action="store_true", help="really send (default: dry run)")
    ap.add_argument("--no-description", action="store_true", help="skip the page description update")
    a = ap.parse_args()

    zp = Path(a.file)
    if not zp.is_file():
        raise SystemExit(f"File not found: {zp}")
    with tempfile.TemporaryDirectory() as td:
        info = release_info(a.tag, td)
    for k in ("nexus_file_id", "nexus_mod_uid"):
        if not info.get(k):
            raise SystemExit(f"No {k} for {a.tag} in .github/nexus-mods.json")
    size = zp.stat().st_size
    print(f"mod={info['mod']} version={info['version']} file_group={info['nexus_file_id']} mod_uid={info['nexus_mod_uid']}")
    print(f"name={info['display_name']!r} category={info['nexus_category']} archive_existing={info['nexus_archive_existing']} "
          f"update_mod_version={info['nexus_update_mod_version']}")
    print(f"file={zp} ({size} bytes)\nchangelog:\n{info['changelog']}")
    if not a.apply:
        print("\nDRY RUN: nothing sent. Add --apply to upload.")
        return
    try:
        key = nexus._key()
    except nexus.NexusError as e:
        raise SystemExit(str(e))

    d = api(key, "/uploads/multipart", "POST", {"filename": zp.name, "size_bytes": str(size)})["data"]
    uid, urls, psize = d["id"], d["part_presigned_urls"], d["part_size_bytes"]
    print(f"upload session {uid}: {len(urls)} parts")
    parts = []
    with zp.open("rb") as f:
        for n, url in enumerate(urls, 1):
            chunk = f.read(psize)
            req = urllib.request.Request(url, method="PUT", data=chunk, headers={"Content-Type": "application/octet-stream"})
            with urllib.request.urlopen(req, timeout=600) as r:
                etag = (r.headers.get("ETag") or "").replace('"', "")
            if not etag:
                raise SystemExit(f"No ETag for part {n}")
            parts.append((n, etag))
    xml = "<CompleteMultipartUpload>\n" + "\n".join(
        f"  <Part>\n    <PartNumber>{n}</PartNumber>\n    <ETag>{e}</ETag>\n  </Part>" for n, e in parts
    ) + "\n</CompleteMultipartUpload>"
    req = urllib.request.Request(d["complete_presigned_url"], method="POST", data=xml.encode(),
                                 headers={"Content-Type": "application/xml"})
    urllib.request.urlopen(req, timeout=120).read()
    print("multipart completed")
    api(key, f"/uploads/{uid}/finalise", "POST")
    for i in range(60):
        st = api(key, f"/uploads/{uid}")["data"]["state"]
        print(f"upload state: {st}")
        if st == "available":
            break
        time.sleep(min(2 * 1.5 ** i, 30))
    else:
        raise SystemExit("Upload processing timed out")
    body = {
        "upload_id": uid, "name": info["display_name"], "version": info["version"],
        "file_category": info["nexus_category"], "archive_existing_file": info["nexus_archive_existing"] == "true",
        "update_mod_version": info["nexus_update_mod_version"] == "true",
    }
    if info.get("nexus_file_description"):
        body["description"] = info["nexus_file_description"]
    res = api(key, f"/mod-files/{info['nexus_file_id']}/versions", "POST", body)
    print("file version created:", json.dumps(res)[:400])
    if info["changelog"] and info.get("nexus_changelog_mod_uid"):
        api(key, f"/mods/{info['nexus_changelog_mod_uid']}/changelogs", "POST",
            {"version": info["version"], "changelog": info["changelog"]})
        print("changelog added")
    if not a.no_description:
        r = subprocess.run(["pwsh", "-NoProfile", "-File", str(REPO / "scripts" / "nexus-description.ps1"), info["mod"], "-Send"])
        if r.returncode != 0:
            print("WARNING: description update failed (cosmetic).", file=sys.stderr)


if __name__ == "__main__":
    main()
