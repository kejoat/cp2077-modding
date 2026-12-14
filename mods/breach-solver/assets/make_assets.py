# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Draws the overlay images of Breach Solver and the files WolvenKit needs.

Pure Python (zlib only, no Pillow). Shapes are white on transparent; the mod
tints them with the highlight colour and sets the opacity from script.

    python make_assets.py                     # writes the four PNGs next to this file
    python make_assets.py --build <dir>       # also writes the atlas sources into <dir>
    python make_assets.py --patch-xbm <json>  # sets the UI texture setup in a serialized .xbm
    python make_assets.py --check-archive <archive>  # checks the packed archive (paths, index)

``--build`` writes, under <dir>:
  raw/<RES_DIR>/breach_solver_ui.png             the packed atlas texture (WolvenKit `import`)
  json/<RES_DIR>/breach_solver_ui.inkatlas.json  the atlas, one part per image (`convert deserialize`)
build.ps1 runs the WolvenKit steps. The part rectangles are in ``ATLAS`` and
mirrored by the tests (tests/test_assets.py).

Shapes (texture pixels, all with a transparent margin of MARGIN so atlas
neighbours and mip levels do not bleed into each other):
  cell_frame  256 x 256: outline of a square with the top-right and bottom-left
              corners cut at 45 degrees (STROKE wide), plus thin accent lines
              parallel to those two cuts inside the frame.
  cell_fill   256 x 256: the same chamfered square, filled.
  arrow_head  64 x 64: a filled triangle pointing down, base on the top
              margin, tip on the bottom margin (the script sets its aspect).
  line_dot    32 x 32: a filled diamond.
"""

from __future__ import annotations

import json
import math
import os
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))

# Resource paths inside the archive (own namespace, so no ArchiveXL needed).
RES_DIR = "breach_solver\\ui"
ATLAS_NAME = "breach_solver_ui"

SS = 4  # supersampling per axis

FRAME_SIZE = 256
MARGIN = 2.0  # transparent border of every image, in texels
STROKE = 6.0  # frame stroke
CHAMFER = 28.0  # cut corner, measured along the edge of the shape box
ACCENT = 4.0  # accent line width (0.2.10: 3 -> 4, so the corner lines show at 1080p)
ACCENT_INSET = 16.0  # distance of the accent's centre line from the shape's outer edge
ACCENT_ARM = 0.29  # where the accent's straight arms end, as a fraction of the shape box from the corner

ARROW_SIZE = 64
DOT_SIZE = 32

# Atlas: 512 x 512, parts with gaps (x, y, w, h).
ATLAS_W = 512
ATLAS_H = 512
ATLAS = {
    "cell_frame": (0, 0, 256, 256),
    "cell_fill": (256, 0, 256, 256),
    "arrow_head": (32, 288, 64, 64),
    "line_dot": (128, 288, 32, 32),
}


# ---- PNG ----

def png_bytes(w: int, h: int, alpha: list[float]) -> bytes:
    """White RGBA image; alpha[y * w + x] in 0..1. White RGB everywhere, so
    bilinear filtering never pulls in a dark fringe."""
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            a = alpha[y * w + x]
            raw += bytes((255, 255, 255, max(0, min(255, int(round(a * 255.0))))))

    def chunk(tag: bytes, data: bytes) -> bytes:
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    return png


def write_png(path: str, w: int, h: int, alpha: list[float]) -> None:
    with open(path, "wb") as f:
        f.write(png_bytes(w, h, alpha))


def render(w: int, h: int, inside) -> list[float]:
    """Coverage of the predicate inside(x, y) (texel units, y down) per pixel."""
    out = [0.0] * (w * h)
    step = 1.0 / SS
    offs = [(i + 0.5) * step for i in range(SS)]
    n = float(SS * SS)
    for py in range(h):
        for px in range(w):
            hits = 0
            for oy in offs:
                y = py + oy
                for ox in offs:
                    if inside(px + ox, y):
                        hits += 1
            out[py * w + px] = hits / n
    return out


# ---- shapes ----

def chamfer_box(x: float, y: float, b: float, c: float, d: float) -> bool:
    """Inside the chamfered square [0, b]^2 (cut top right and bottom left by
    c along the edges), shrunk by d on every side."""
    if x < d or y < d or x > b - d or y > b - d:
        return False
    lim = b - c - d * math.sqrt(2.0)
    return x - y <= lim and y - x <= lim


def seg_dist(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    t = (wx * vx + wy * vy) / (vx * vx + vy * vy)
    t = max(0.0, min(1.0, t))
    dx, dy = ax + t * vx - px, ay + t * vy - py
    return math.hypot(dx, dy)


def accent_polyline(b: float, c: float, d: float, arm: float):
    """The top-right accent: the outer contour offset inwards by d, from the
    top edge (x = b - arm) over the cut to the right edge (y = arm)."""
    r2 = math.sqrt(2.0)
    p1 = (b - arm, d)
    p2 = (b - c - d * r2 + d, d)  # top edge meets the offset cut
    p3 = (b - d, c + d * r2 - d)  # offset cut meets the right edge
    p4 = (b - d, arm)
    return [p1, p2, p3, p4]


def frame_inside_factory():
    b = FRAME_SIZE - 2.0 * MARGIN
    arm = ACCENT_ARM * b
    tr = accent_polyline(b, CHAMFER, ACCENT_INSET, arm)
    bl = [(b - x, b - y) for (x, y) in tr]  # point mirror through the centre
    half = ACCENT / 2.0

    def inside(x, y):
        x -= MARGIN
        y -= MARGIN
        if chamfer_box(x, y, b, CHAMFER, 0.0) and not chamfer_box(x, y, b, CHAMFER, STROKE):
            return True
        for poly in (tr, bl):
            for i in range(len(poly) - 1):
                if seg_dist(x, y, *poly[i], *poly[i + 1]) <= half:
                    return True
        return False

    return inside


def fill_inside(x, y):
    b = FRAME_SIZE - 2.0 * MARGIN
    return chamfer_box(x - MARGIN, y - MARGIN, b, CHAMFER, 0.0)


def arrow_inside(x, y):
    s = float(ARROW_SIZE)
    top, bottom = MARGIN, s - MARGIN
    if y < top or y > bottom:
        return False
    half = (s / 2.0 - MARGIN) * (bottom - y) / (bottom - top)
    return abs(x - s / 2.0) <= half


def dot_inside(x, y):
    s = float(DOT_SIZE)
    r = s / 2.0 - MARGIN / 2.0
    return abs(x - s / 2.0) + abs(y - s / 2.0) <= r


SHAPES = {
    "cell_frame": (FRAME_SIZE, frame_inside_factory),
    "cell_fill": (FRAME_SIZE, lambda: fill_inside),
    "arrow_head": (ARROW_SIZE, lambda: arrow_inside),
    "line_dot": (DOT_SIZE, lambda: dot_inside),
}


# ---- WolvenKit sources ----

def rp(path: str | None) -> dict:
    if path is None:
        return {"DepotPath": {"$type": "ResourcePath", "$storage": "uint64", "$value": "0"}, "Flags": "Soft"}
    return {"DepotPath": {"$type": "ResourcePath", "$storage": "string", "$value": path}, "Flags": "Soft"}


def header() -> dict:
    return {"WolvenKitVersion": "9.1.1", "WKitJsonVersion": "0.0.9", "GameVersion": 2310, "DataType": "CR2W"}


def atlas_json() -> dict:
    tex = RES_DIR + "\\" + ATLAS_NAME + ".xbm"
    parts = []
    for name, (x, y, w, h) in ATLAS.items():
        parts.append({
            "$type": "inkTextureAtlasMapper",
            "clippingRectInPixels": {"$type": "Rect", "bottom": 0, "left": 0, "right": 0, "top": 0},
            "clippingRectInUVCoords": {
                "$type": "RectF",
                "Bottom": (y + h) / ATLAS_H,
                "Left": x / ATLAS_W,
                "Right": (x + w) / ATLAS_W,
                "Top": y / ATLAS_H,
            },
            "partName": {"$type": "CName", "$storage": "string", "$value": name},
        })
    # One texture for every resolution slot (4K, 1080p, 720p): the game
    # scales it; the mip chain keeps it clean when drawn smaller.
    slots = [{"$type": "inkTextureSlot", "parts": parts, "slices": [], "texture": rp(tex)} for _ in range(3)]
    root = {
        "$type": "inkTextureAtlas",
        "activeTexture": "StaticTexture",
        "cookingPlatform": "PLATFORM_PC",
        "dynamicTexture": rp(None),
        "dynamicTextureSlot": {"$type": "inkDynamicTextureSlot", "parts": [], "texture": rp(None)},
        "isSingleTextureMode": 0,
        "parts": [],
        "slices": [],
        "slots": {"Elements": slots},
        "texture": rp(None),
        "textureResolution": "UltraHD_3840_2160",
    }
    return {"Header": header(), "Data": {"Version": 195, "BuildVersion": 0, "RootChunk": root,
                                         "EmbeddedFiles": []}}


# Texture setup. 0.2.9 set isStreamable 0 (as the game's own UI atlases) on the
# texture WolvenKit had imported as streamable, and the game never loaded the
# atlas (issue #27). The game's non-streamed textures keep their pixel buffer
# inline with the file, but WolvenKit 9.1.1 packs every buffer as a separate
# (not inline) segment, which the game uses for streamed textures. So the
# texture stays streamable, as WolvenKit imports it and as WolvenKit-made
# texture mods ship; only the group (UI) and gamma are set. Uncompressed RGBA
# with a mip chain, so the shapes stay clean when drawn smaller.
XBM_SETUP = {
    "group": "TEXG_Generic_UI",
    "compression": "TCM_None",
    "hasMipchain": 1,
    "isGamma": 1,
    "isStreamable": 1,
    "allowTextureDowngrade": 0,
}


def patch_xbm(path: str) -> None:
    """Sets XBM_SETUP in a texture serialized by WolvenKit (`convert serialize`)."""
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
    root = d["Data"]["RootChunk"]
    if root.get("$type") != "CBitmapTexture":
        raise SystemExit("not a CBitmapTexture: " + path)
    root["setup"].update(XBM_SETUP)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=2)


# ---- archive check (RDAR, the game's .archive format) ----

def fnv1a64(text: str) -> int:
    """Hash of a resource path in an archive (FNV-1a 64 of the lower-case path with backslashes)."""
    h = 0xCBF29CE484222325
    for b in text.lower().replace("/", "\\").encode("utf-8"):
        h ^= b
        h = (h * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return h


def _crc64_table() -> list[int]:
    table = []
    for i in range(256):
        c = i
        for _ in range(8):
            c = (c >> 1) ^ 0xC96C5795D7870F42 if c & 1 else c >> 1
        table.append(c)
    return table


_CRC64 = _crc64_table()


def crc64(data: bytes) -> int:
    """CRC-64/XZ, the checksum of an archive's index (as WolvenKit writes it)."""
    c = 0xFFFFFFFFFFFFFFFF
    for b in data:
        c = _CRC64[(c ^ b) & 0xFF] ^ (c >> 8)
    return c ^ 0xFFFFFFFFFFFFFFFF


def read_archive(path: str) -> dict:
    """Header and index of an .archive: {version, crc_ok, files: {hash: (inline, [(offset, zsize, size)])}}."""
    with open(path, "rb") as f:
        data = f.read()
    magic, version, ipos, isize = struct.unpack_from("<4sIQI", data, 0)
    if magic != b"RDAR":
        raise ValueError("not an archive: " + path)
    index = data[ipos:ipos + isize]
    _, _, crc, nfiles, nsegs, ndeps = struct.unpack_from("<IIQIII", index, 0)
    entries = [struct.unpack_from("<QqIIIII", index, 28 + 56 * i) for i in range(nfiles)]
    segbase = 28 + 56 * nfiles
    segs = [struct.unpack_from("<QII", index, segbase + 16 * i) for i in range(nsegs)]
    files = {}
    for h, _, inline, s0, s1, _, _ in entries:
        files[h] = (inline, segs[s0:s1])
    return {"version": version, "crc_ok": crc64(index[16:]) == crc, "files": files, "size": len(data)}


def check_archive(path: str) -> list[str]:
    """Problems with the built archive (empty list = fine)."""
    a = read_archive(path)
    problems = []
    if a["version"] != 12:
        problems.append("archive version %d (expected 12)" % a["version"])
    if not a["crc_ok"]:
        problems.append("index checksum does not match")
    want = {
        RES_DIR + "\\" + ATLAS_NAME + ".inkatlas": 1,  # segments: the file
        RES_DIR + "\\" + ATLAS_NAME + ".xbm": 2,  # the file and its pixel buffer
    }
    for res, nseg in want.items():
        entry = a["files"].get(fnv1a64(res))
        if entry is None:
            problems.append("missing " + res)
        elif len(entry[1]) != nseg:
            problems.append("%s has %d segments (expected %d)" % (res, len(entry[1]), nseg))
        else:
            for off, zsize, size in entry[1]:
                if off + zsize > a["size"]:
                    problems.append(res + ": segment beyond the end of the file")
    if len(a["files"]) != len(want):
        problems.append("%d files in the archive (expected %d)" % (len(a["files"]), len(want)))
    return problems


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[0] == "--patch-xbm":
        patch_xbm(argv[1])
        print("patched", argv[1])
        return 0
    if len(argv) == 2 and argv[0] == "--check-archive":
        problems = check_archive(argv[1])
        for p in problems:
            print("archive check: " + p)
        if problems:
            return 1
        print("archive check: OK", argv[1])
        return 0
    images = {}
    for name, (size, factory) in SHAPES.items():
        alpha = render(size, size, factory())
        images[name] = (size, alpha)
        write_png(os.path.join(HERE, name + ".png"), size, size, alpha)
        print("wrote", name + ".png")
    if len(argv) == 2 and argv[0] == "--build":
        out = argv[1]
        rel = RES_DIR.replace("\\", os.sep)
        raw_dir = os.path.join(out, "raw", rel)
        json_dir = os.path.join(out, "json", rel)
        os.makedirs(raw_dir, exist_ok=True)
        os.makedirs(json_dir, exist_ok=True)
        atlas = [0.0] * (ATLAS_W * ATLAS_H)
        for name, (x, y, w, h) in ATLAS.items():
            size, alpha = images[name]
            assert size == w == h, name
            for yy in range(h):
                atlas[(y + yy) * ATLAS_W + x:(y + yy) * ATLAS_W + x + w] = alpha[yy * w:(yy + 1) * w]
        write_png(os.path.join(raw_dir, ATLAS_NAME + ".png"), ATLAS_W, ATLAS_H, atlas)
        with open(os.path.join(json_dir, ATLAS_NAME + ".inkatlas.json"), "w", encoding="utf-8", newline="\n") as f:
            json.dump(atlas_json(), f, indent=2)
        print("wrote atlas sources to", out)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
