# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the mod's image archive (assets/make_assets.py) and its agreement with CapacityTooltip.reds.

Run from the repository root:
    python -I -m unittest discover -s mods/cyberpsycho/tests
"""

from __future__ import annotations

import importlib.util
import json
import os
import re
import struct
import unittest
import zlib

MOD = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
_spec = importlib.util.spec_from_file_location("cp_make_assets", os.path.join(MOD, "assets", "make_assets.py"))
A = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(A)


def png_chunks(path: str) -> list[tuple[bytes, bytes]]:
    with open(path, "rb") as f:
        data = f.read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    out, i = [], 8
    while i < len(data):
        n, tag = struct.unpack_from(">I4s", data, i)
        out.append((tag, data[i + 8:i + 8 + n]))
        i += 12 + n
    return out


class Tile(unittest.TestCase):
    def test_picture(self):
        chunks = png_chunks(A.IMAGE)
        # pixels only, no metadata
        self.assertEqual({t for t, _ in chunks}, {b"IHDR", b"IDAT", b"IEND"})
        w, h, depth, colour = struct.unpack(">IIBB", chunks[0][1][:10])
        self.assertEqual((w, h, depth, colour), (A.SIZE, A.SIZE, 8, 6))
        raw = zlib.decompress(b"".join(c for t, c in chunks if t == b"IDAT"))
        stride = w * 4 + 1
        self.assertEqual({raw[y * stride] for y in range(h)}, {0})  # written unfiltered

        def alpha(x: int, y: int) -> int:
            return raw[y * stride + 1 + x * 4 + 3]

        x0, y0, tw, th = A.TILE
        self.assertTrue(x0 > 0 and y0 > 0 and x0 + tw < w and y0 + th < h)  # a transparent border
        outside = [alpha(x, y) for y in range(h) for x in range(w) if not (x0 <= x < x0 + tw and y0 <= y < y0 + th)]
        self.assertEqual(max(outside), 0)
        self.assertEqual(alpha(x0 + tw // 2, y0 + th // 2), 255)
        self.assertEqual(alpha(x0 + 2, y0 + 2), 0)  # cut corners
        # transparent pixels carry the background colour, so no dark edge appears when it is drawn smaller
        self.assertEqual(raw[1:4], bytes((160, 118, 54)))

    def test_twice_the_size_it_is_drawn_at(self):
        with open(os.path.join(MOD, "r6", "scripts", "Cyberpsycho", "CapacityTooltip.reds"), encoding="utf-8") as f:
            text = f.read()
        w, h = map(float, re.search(r"icon\.SetSize\(Vector2\(([\d.]+), ([\d.]+)\)\);", text).groups())
        self.assertEqual((2 * w, 2 * h), A.TILE[2:])
        path = (A.RES_DIR + "\\" + A.NAME + ".inkatlas").replace("\\", "\\\\")
        self.assertIn('r"' + path + '"', text)
        self.assertIn('n"' + A.PART + '"', text)


class Archive(unittest.TestCase):
    def test_atlas(self):
        root = A.atlas_json()["Data"]["RootChunk"]
        slots = root["slots"]["Elements"]
        self.assertEqual(len(slots), 3)
        for slot in slots:
            self.assertEqual(slot["texture"]["DepotPath"]["$value"], "cyberpsycho\\ui\\cyberpsycho_ui.xbm")
            self.assertEqual([p["partName"]["$value"] for p in slot["parts"]], [A.PART])
            uv = slot["parts"][0]["clippingRectInUVCoords"]
            self.assertEqual(tuple(round(uv[k] * A.SIZE) for k in ("Left", "Top", "Right", "Bottom")), (3, 12, 253, 244))

    def test_declared_as_build_output(self):
        with open(os.path.join(MOD, "build-outputs.json"), encoding="utf-8") as f:
            d = json.load(f)
        self.assertEqual(d, {"outputs": ["archive/pc/mod/cyberpsycho-ui.archive"], "build": "assets/build.ps1",
                             "tool": "wolvenkit"})

    def test_built_archive(self):
        path = os.path.join(MOD, "archive", "pc", "mod", "cyberpsycho-ui.archive")
        if not os.path.exists(path):
            self.skipTest("not built (assets/build.ps1)")
        self.assertEqual(A.check_archive(path), [])


if __name__ == "__main__":
    unittest.main()
