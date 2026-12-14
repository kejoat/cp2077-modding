# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the overlay images (assets/make_assets.py) and their agreement with Overlay.reds.

Run from the mod folder:
    python -m unittest discover -s tests
"""

from __future__ import annotations

import math
import os
import re
import struct
import sys
import unittest
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.dirname(HERE)
ASSETS = os.path.join(MOD, "assets")
for p in (HERE, ASSETS):
    if p not in sys.path:
        sys.path.insert(0, p)

import make_assets as A  # noqa: E402
import overlay_ref as O  # noqa: E402

OVERLAY = os.path.join(MOD, "r6", "scripts", "BreachSolver", "Overlay.reds")


def reds_float(name):
    """The value a constant function `name() -> Float { return x; }` in Overlay.reds returns."""
    with open(OVERLAY, encoding="utf-8") as f:
        src = f.read()
    m = re.search(r"func " + name + r"\(\) -> Float \{\s*return ([0-9.]+)(?: / ([0-9.]+))?;", src)
    if not m:
        raise AssertionError(name + " not found")
    v = float(m.group(1))
    if m.group(2):
        v /= float(m.group(2))
    return v


def reds_int(name):
    """The value a constant function `name() -> Int32 { return n; }` in Overlay.reds returns."""
    with open(OVERLAY, encoding="utf-8") as f:
        src = f.read()
    m = re.search(r"func " + name + r"\(\) -> Int32 \{\s*return ([0-9]+);", src)
    if not m:
        raise AssertionError(name + " not found")
    return int(m.group(1))


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    assert head[:8] == b"\x89PNG\r\n\x1a\n"
    return struct.unpack(">II", head[16:24])


class Agreement(unittest.TestCase):
    def test_texture_constants_match_the_script(self):
        self.assertEqual(reds_float("BSTexFrame"), A.FRAME_SIZE)
        self.assertEqual(reds_float("BSTexMargin"), A.MARGIN)
        self.assertEqual(reds_float("BSTexStroke"), A.STROKE)
        self.assertEqual(reds_float("BSTexChamfer"), A.CHAMFER)
        self.assertAlmostEqual(reds_float("BSHeadImageScale"), A.ARROW_SIZE / (A.ARROW_SIZE - 2.0 * A.MARGIN))
        self.assertAlmostEqual(reds_float("BSDotImageScale"), A.DOT_SIZE / (A.DOT_SIZE - A.MARGIN))
        self.assertEqual(reds_float("BSTexAccent"), A.ACCENT)
        self.assertEqual(reds_float("BSTexAccentInset"), A.ACCENT_INSET)
        self.assertEqual(reds_float("BSTexAccentArm"), A.ACCENT_ARM)
        # and the Python mirror of the script
        self.assertEqual((O.TEX_FRAME, O.TEX_MARGIN, O.TEX_STROKE, O.TEX_CHAMFER),
                         (A.FRAME_SIZE, A.MARGIN, A.STROKE, A.CHAMFER))
        self.assertEqual((O.TEX_ACCENT, O.TEX_ACCENT_INSET, O.TEX_ACCENT_ARM),
                         (A.ACCENT, A.ACCENT_INSET, A.ACCENT_ARM))

    def test_script_constants_match_the_mirror(self):
        self.assertEqual(reds_float("BSClassicMinStroke"), O.CLASSIC_MIN_STROKE)
        self.assertEqual(reds_float("BSClassicMinAccent"), O.CLASSIC_MIN_ACCENT)
        self.assertEqual(reds_float("BSFillBrightness"), O.FILL_BRIGHTNESS)
        self.assertEqual(reds_int("BSFillDefaultPct"), O.FILL_DEFAULT_PCT)
        self.assertEqual(reds_int("BSAtlasChecks"), O.ATLAS_CHECKS)
        with open(os.path.join(MOD, "r6", "scripts", "BreachSolver", "Settings.reds"), encoding="utf-8") as f:
            self.assertIn("public let fillStrength: Int32 = %d;" % O.FILL_DEFAULT_PCT, f.read())

    def test_script_uses_the_atlas_path_and_parts(self):
        with open(OVERLAY, encoding="utf-8") as f:
            src = f.read()
        path = (A.RES_DIR + "\\" + A.ATLAS_NAME + ".inkatlas").replace("\\", "\\\\")
        self.assertIn('r"' + path + '"', src)
        for part in A.ATLAS:
            self.assertIn('n"' + part + '"', src)


class Shapes(unittest.TestCase):
    def test_frame(self):
        inside = A.frame_inside_factory()
        s, m = A.FRAME_SIZE, A.MARGIN
        mid = s / 2.0
        # the stroke on all four sides, in the middle of each edge
        for x, y in ((mid, m + 1), (mid, s - m - 1), (m + 1, mid), (s - m - 1, mid)):
            self.assertTrue(inside(x, y), (x, y))
        # transparent margin, centre and the cut corners
        for x, y in ((0.5, mid), (mid, 0.5), (mid, mid), (s - m - 2, m + 2), (m + 2, s - m - 2)):
            self.assertFalse(inside(x, y), (x, y))
        # the uncut corners are square
        self.assertTrue(inside(m + 1, m + 1))
        self.assertTrue(inside(s - m - 1, s - m - 1))
        # the cut runs at 45 degrees from (b - c, 0) to (b, c) of the shape box
        b, c = s - 2 * m, A.CHAMFER
        for k in (0.25, 0.5, 0.75):
            x, y = m + (b - c) + k * c, m + k * c
            self.assertTrue(inside(x - 1.0, y + 1.0))
            self.assertFalse(inside(x + 1.0, y - 1.0))

    def test_accents_are_point_symmetric_and_inside(self):
        inside = A.frame_inside_factory()
        s = float(A.FRAME_SIZE)
        b = s - 2 * A.MARGIN
        poly = A.accent_polyline(b, A.CHAMFER, A.ACCENT_INSET, A.ACCENT_ARM * b)
        for x, y in poly:
            self.assertTrue(inside(x + A.MARGIN, y + A.MARGIN))
            self.assertTrue(inside(s - (x + A.MARGIN), s - (y + A.MARGIN)))
        # the accent's diagonal is parallel to the cut
        (x2, y2), (x3, y3) = poly[1], poly[2]
        self.assertAlmostEqual(x3 - x2, y3 - y2)
        # and clear of the stroke
        self.assertGreater(A.ACCENT_INSET - A.ACCENT / 2.0, A.STROKE + 2.0)

    def test_fill_is_the_frame_outline(self):
        inside = A.frame_inside_factory()
        for x in range(0, A.FRAME_SIZE, 7):
            for y in range(0, A.FRAME_SIZE, 7):
                if inside(x + 0.5, y + 0.5):
                    self.assertTrue(A.fill_inside(x + 0.5, y + 0.5), (x, y))

    def test_arrow_points_down(self):
        s, m = float(A.ARROW_SIZE), A.MARGIN
        self.assertTrue(A.arrow_inside(m + 0.5, m + 0.1))  # back corners on the top margin
        self.assertTrue(A.arrow_inside(s - m - 0.5, m + 0.1))
        self.assertTrue(A.arrow_inside(s / 2.0, s - m - 0.1))  # tip on the bottom margin
        self.assertFalse(A.arrow_inside(m + 1.0, s - m - 1.0))
        self.assertFalse(A.arrow_inside(s / 2.0, m - 0.5))

    def test_dot_is_a_diamond(self):
        s = float(A.DOT_SIZE)
        r = (s - A.MARGIN) / 2.0
        self.assertTrue(A.dot_inside(s / 2.0, s / 2.0 - r + 0.1))
        self.assertFalse(A.dot_inside(s / 2.0 - r / 2.0 - 0.5, s / 2.0 - r / 2.0 - 0.5))


class Atlas(unittest.TestCase):
    def test_parts_fit_and_do_not_touch(self):
        rects = list(A.ATLAS.items())
        for name, (x, y, w, h) in rects:
            self.assertGreaterEqual(x, 0)
            self.assertGreaterEqual(y, 0)
            self.assertLessEqual(x + w, A.ATLAS_W)
            self.assertLessEqual(y + h, A.ATLAS_H)
            self.assertEqual(w, h)
        for i, (n1, (x1, y1, w1, h1)) in enumerate(rects):
            for n2, (x2, y2, w2, h2) in rects[i + 1:]:
                apart = x1 + w1 <= x2 or x2 + w2 <= x1 or y1 + h1 <= y2 or y2 + h2 <= y1
                self.assertTrue(apart, (n1, n2))

    def test_atlas_json_uvs(self):
        root = A.atlas_json()["Data"]["RootChunk"]
        slots = root["slots"]["Elements"]
        self.assertEqual(len(slots), 3)
        for slot in slots:
            self.assertEqual(slot["texture"]["DepotPath"]["$value"], A.RES_DIR + "\\" + A.ATLAS_NAME + ".xbm")
            got = {p["partName"]["$value"]: p["clippingRectInUVCoords"] for p in slot["parts"]}
            self.assertEqual(set(got), set(A.ATLAS))
            for name, (x, y, w, h) in A.ATLAS.items():
                uv = got[name]
                self.assertAlmostEqual(uv["Left"] * A.ATLAS_W, x)
                self.assertAlmostEqual(uv["Top"] * A.ATLAS_H, y)
                self.assertAlmostEqual(uv["Right"] * A.ATLAS_W, x + w)
                self.assertAlmostEqual(uv["Bottom"] * A.ATLAS_H, y + h)


class Texture(unittest.TestCase):
    def test_xbm_stays_streamable(self):
        # issue #27: a non-streamed texture needs its pixel buffer inline with the file, which
        # WolvenKit 9.1.1 does not write; the game never loaded the 0.2.9 atlas
        self.assertEqual(A.XBM_SETUP["isStreamable"], 1)
        self.assertEqual(A.XBM_SETUP["group"], "TEXG_Generic_UI")

    def test_patch_keeps_other_fields(self):
        import json
        import tempfile
        d = {"Data": {"RootChunk": {"$type": "CBitmapTexture", "setup": {
            "group": "TEXG_Generic_Color", "isStreamable": 1, "rawFormat": "TRF_TrueColor"}}}}
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "t.xbm.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(d, f)
            A.patch_xbm(path)
            with open(path, encoding="utf-8") as f:
                setup = json.load(f)["Data"]["RootChunk"]["setup"]
        self.assertEqual(setup["rawFormat"], "TRF_TrueColor")
        for k, v in A.XBM_SETUP.items():
            self.assertEqual(setup[k], v)


class ArchiveFormat(unittest.TestCase):
    def test_hashes(self):
        # FNV-1a 64 of the lower-case depot path (WolvenKit `hash` gives the same numbers)
        self.assertEqual(A.fnv1a64("breach_solver\\ui\\breach_solver_ui.inkatlas"), 16605294770765559401)
        self.assertEqual(A.fnv1a64("Breach_Solver/UI/breach_solver_ui.xbm"), 12805951941386207195)

    def test_crc64_xz(self):
        self.assertEqual(A.crc64(b"123456789"), 0x995DC9BBDF1939FA)


class Files(unittest.TestCase):
    def test_pngs_are_current(self):
        """The committed PNGs are what the generator draws (regenerate with make_assets.py)."""
        for name, (size, factory) in A.SHAPES.items():
            with self.subTest(name=name):
                path = os.path.join(ASSETS, name + ".png")
                self.assertEqual(png_size(path), (size, size))
                alpha = A.render(size, size, factory())
                with open(path, "rb") as f:
                    self.assertEqual(A.png_bytes(size, size, alpha), f.read())

    def test_archive_exists(self):
        # build output (git-ignored like the plugin DLL): checked only when built
        path = os.path.join(MOD, "archive", "pc", "mod", "breach-solver-ui.archive")
        if not os.path.isfile(path):
            self.skipTest("not built (assets/build.ps1)")
        with open(path, "rb") as f:
            self.assertEqual(f.read(4), b"RDAR")
        self.assertEqual(A.check_archive(path), [])


if __name__ == "__main__":
    unittest.main()
