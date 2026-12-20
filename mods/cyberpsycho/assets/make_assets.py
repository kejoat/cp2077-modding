# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Writes the files WolvenKit needs for the mod's image archive (build.ps1 runs the steps).

The one image is cyberpsychosis_tile.png (next to this file), the icon in the hover text of the capacity bar's
blue part: 256 x 256, the tile in TILE, transparent around it. It has no frame: the script keeps the outline of the
game's perk tile in front of it. It is drawn at 125 x 116 (the size of the game's
perk tiles at 4K), so the texture has twice that and a mip chain.

    python make_assets.py --build <dir>              # atlas sources into <dir>
    python make_assets.py --patch-xbm <json>         # UI texture setup in a serialized .xbm
    python make_assets.py --check-archive <archive>  # paths, segments and index of the packed archive

The archive reader, the resource path hash and the texture setup are the ones of Breach Solver's image archive
(mods/breach-solver/assets/make_assets.py), which the game is known to load.
"""

from __future__ import annotations

import importlib.util
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location(
    "bs_make_assets", os.path.join(HERE, "..", "..", "breach-solver", "assets", "make_assets.py"))
BS = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(BS)

RES_DIR = "cyberpsycho\\ui"
NAME = "cyberpsycho_ui"
PART = "cyberpsychosis"
IMAGE = os.path.join(HERE, "cyberpsychosis_tile.png")
SIZE = 256
TILE = (3, 12, 250, 232)  # x, y, w, h in the image


def atlas_json() -> dict:
    x, y, w, h = TILE
    part = {
        "$type": "inkTextureAtlasMapper",
        "clippingRectInPixels": {"$type": "Rect", "bottom": 0, "left": 0, "right": 0, "top": 0},
        "clippingRectInUVCoords": {"$type": "RectF", "Bottom": (y + h) / SIZE, "Left": x / SIZE,
                                   "Right": (x + w) / SIZE, "Top": y / SIZE},
        "partName": {"$type": "CName", "$storage": "string", "$value": PART},
    }
    slot = {"$type": "inkTextureSlot", "parts": [part], "slices": [], "texture": BS.rp(RES_DIR + "\\" + NAME + ".xbm")}
    root = {
        "$type": "inkTextureAtlas",
        "activeTexture": "StaticTexture",
        "cookingPlatform": "PLATFORM_PC",
        "dynamicTexture": BS.rp(None),
        "dynamicTextureSlot": {"$type": "inkDynamicTextureSlot", "parts": [], "texture": BS.rp(None)},
        "isSingleTextureMode": 0,
        "parts": [],
        "slices": [],
        "slots": {"Elements": [slot, slot, slot]},  # 4K, 1080p, 720p: the same texture
        "texture": BS.rp(None),
        "textureResolution": "UltraHD_3840_2160",
    }
    return {"Header": BS.header(), "Data": {"Version": 195, "BuildVersion": 0, "RootChunk": root, "EmbeddedFiles": []}}


def build(out: str) -> None:
    rel = RES_DIR.replace("\\", os.sep)
    raw, js = os.path.join(out, "raw", rel), os.path.join(out, "json", rel)
    os.makedirs(raw, exist_ok=True)
    os.makedirs(js, exist_ok=True)
    shutil.copyfile(IMAGE, os.path.join(raw, NAME + ".png"))
    with open(os.path.join(js, NAME + ".inkatlas.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(atlas_json(), f, indent=2)


def check_archive(path: str) -> list[str]:
    """Problems with the built archive (empty list = fine): exactly our two files, nothing of the game."""
    a = BS.read_archive(path)
    problems = [] if a["version"] == 12 else ["archive version %d (expected 12)" % a["version"]]
    if not a["crc_ok"]:
        problems.append("index checksum does not match")
    want = {BS.fnv1a64(RES_DIR + "\\" + NAME + ".inkatlas"): 1, BS.fnv1a64(RES_DIR + "\\" + NAME + ".xbm"): 2}
    got = {h: len(segs) for h, (_, segs) in a["files"].items()}
    if got != want:
        problems.append("files and segments are %r (expected %r)" % (got, want))
    return problems


def main(argv: list[str]) -> int:
    if len(argv) != 2 or argv[0] not in ("--build", "--patch-xbm", "--check-archive"):
        print(__doc__)
        return 2
    if argv[0] == "--build":
        build(argv[1])
    elif argv[0] == "--patch-xbm":
        BS.patch_xbm(argv[1])
    else:
        problems = check_archive(argv[1])
        print("archive check: " + ("; ".join(problems) or "OK"))
        return 1 if problems else 0
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
