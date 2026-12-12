# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the arrow geometry (overlay_ref.py, mirror of BSArrowPieces).

Run from the repository root:
    python -I -m unittest discover -s mods/breach-solver/tests
"""

from __future__ import annotations

import math
import os
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import overlay_ref as O  # noqa: E402

N = 6
W, H = 80.0, 60.0
GX, GY = 10.0, 6.0
T = 4.0


def cell(r, c):
    return r * N + c


def centre(r, c):
    return (c * (W + GX) + W / 2.0, r * (H + GY) + H / 2.0)


def split(pieces):
    shaft = [p for p in pieces if p[5] == 0.0]
    head = [p for p in pieces if p[5] != 0.0]
    return shaft, head


def arm_endpoints(n, piece):
    x0, y0, x1, y1, angle = O.to_grid(n, piece, W, H, GX, GY)
    cx, cy = (x0 + x1) / 2.0, (y0 + y1) / 2.0
    half = (x1 - x0) / 2.0  # arms are drawn as width = length, height = t
    a = math.radians(angle)  # clockwise on screen (y down)
    dx, dy = math.cos(a) * half, math.sin(a) * half
    return (cx - dx, cy - dy), (cx + dx, cy + dy)


class ArrowGeometry(unittest.TestCase):
    def test_invalid_steps_draw_nothing(self):
        self.assertEqual(O.arrow_pieces(N, 7, 7, W, H, GX, GY, T), [])
        self.assertEqual(O.arrow_pieces(N, cell(0, 0), cell(1, 1), W, H, GX, GY, T), [])
        self.assertEqual(O.arrow_pieces(N, -1, 3, W, H, GX, GY, T), [])
        self.assertEqual(O.arrow_pieces(N, 0, N * N, W, H, GX, GY, T), [])
        self.assertEqual(O.arrow_pieces(0, 0, 1, W, H, GX, GY, T), [])

    def check_step(self, r0, c0, r1, c1, gx=GX, gy=GY):
        pieces = O.arrow_pieces(N, cell(r0, c0), cell(r1, c1), W, H, gx, gy, T)
        shaft, head = split(pieces)
        horizontal = r0 == r1
        size, gap = (W, gx) if horizontal else (H, gy)
        pitch = size + gap
        a0, a1 = (c0, c1) if horizontal else (r0, r1)
        d = 1 if a1 > a0 else -1
        # one shaft piece per crossed cell, in order of the cells, all on the right row/column
        self.assertEqual(len(shaft), abs(a1 - a0) + 1)
        expected_cells = sorted(cell(r0, k) if horizontal else cell(k, c0) for k in range(min(a0, a1), max(a0, a1) + 1))
        self.assertEqual(sorted(int(p[0]) for p in shaft), expected_cells)
        # each piece stays inside its cell extended by half the gap, with thickness T, centred across
        for p in shaft:
            _, x, y, pw, ph, _ = p
            along, length, across, thick = (x, pw, y, ph) if horizontal else (y, ph, x, pw)
            cross = H if horizontal else W
            self.assertGreaterEqual(along, -gap / 2.0 - 1e-6)
            self.assertLessEqual(along + length, size + gap / 2.0 + 1e-6)
            self.assertAlmostEqual(thick, T)
            self.assertAlmostEqual(across + thick / 2.0, cross / 2.0)
        # in grid coordinates the shaft is one continuous bar from start to tip
        spans = []
        for p in shaft:
            x0, y0, x1, y1, _ = O.to_grid(N, p, W, H, gx, gy)
            spans.append((x0, x1) if horizontal else (y0, y1))
        spans.sort()
        for (a_lo, a_hi), (b_lo, b_hi) in zip(spans, spans[1:]):
            self.assertAlmostEqual(a_hi, b_lo)
        start = a0 * pitch + size / 2.0 + d * 0.25 * size
        tip = a1 * pitch + size / 2.0 - d * 0.25 * size
        lo, hi = spans[0][0], spans[-1][1]
        self.assertAlmostEqual(lo, min(start, tip - d * T / 2.0))
        self.assertAlmostEqual(hi, max(start, tip - d * T / 2.0))
        # head: two arms in the target cell, +45 and -45, each with one end on the tip,
        # the other end behind the tip (towards the start) on opposite sides of the bar
        self.assertEqual(len(head), 2)
        self.assertEqual({int(p[0]) for p in head}, {cell(r1, c1)})
        self.assertEqual(sorted(p[5] for p in head), [-45.0, 45.0])
        tcx, tcy = centre(r1, c1)
        tip_pt = (tcx - d * 0.25 * W, tcy) if horizontal else (tcx, tcy - d * 0.25 * H)
        sides = []
        for p in head:
            e1, e2 = arm_endpoints(N, p)
            near, far = (e1, e2) if math.dist(e1, tip_pt) < math.dist(e2, tip_pt) else (e2, e1)
            self.assertAlmostEqual(near[0], tip_pt[0], places=3)
            self.assertAlmostEqual(near[1], tip_pt[1], places=3)
            back = (far[0] - tip_pt[0]) if horizontal else (far[1] - tip_pt[1])
            side = (far[1] - tip_pt[1]) if horizontal else (far[0] - tip_pt[0])
            self.assertLess(back * d, 0)
            sides.append(math.copysign(1, side))
        self.assertEqual(sorted(sides), [-1, 1])

    def test_all_directions_and_lengths(self):
        for (r0, c0, r1, c1) in [(0, 0, 0, 1), (0, 1, 0, 0), (2, 0, 2, 5), (2, 5, 2, 0),
                                 (0, 3, 1, 3), (1, 3, 0, 3), (0, 4, 5, 4), (5, 4, 0, 4)]:
            with self.subTest(step=(r0, c0, r1, c1)):
                self.check_step(r0, c0, r1, c1)

    def test_zero_gap(self):
        self.check_step(1, 1, 1, 4, gx=0.0, gy=0.0)
        self.check_step(4, 2, 0, 2, gx=0.0, gy=0.0)

    def test_intermediate_cells_fully_crossed(self):
        pieces = O.arrow_pieces(N, cell(3, 0), cell(3, 4), W, H, GX, GY, T)
        shaft, _ = split(pieces)
        for p in shaft:
            if int(p[0]) in (cell(3, 1), cell(3, 2), cell(3, 3)):
                self.assertAlmostEqual(p[1], -GX / 2.0)
                self.assertAlmostEqual(p[3], W + GX)

    def test_arm_length_follows_thickness(self):
        thin = split(O.arrow_pieces(N, 0, 1, W, H, GX, GY, 2.0))[1][0]
        thick = split(O.arrow_pieces(N, 0, 1, W, H, GX, GY, 10.0))[1][0]
        self.assertAlmostEqual(thin[3], 0.18 * W)
        self.assertAlmostEqual(thick[3], 30.0)
        self.assertAlmostEqual(thick[4], 10.0)


if __name__ == "__main__":
    unittest.main()
