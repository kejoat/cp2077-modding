# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the overlay geometry (overlay_ref.py, mirror of BSArrowPieces / BSFramePieces).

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
EPS = 1e-4
SIZES = (100.0, 128.0)  # the geometry must not depend on the cell size (2.51: 128)
STEPS = [(0, 0, 0, 1), (0, 1, 0, 0), (2, 0, 2, 5), (2, 5, 2, 0),
         (0, 3, 1, 3), (1, 3, 0, 3), (0, 4, 5, 4), (5, 4, 0, 4), (3, 1, 3, 3), (4, 2, 1, 2)]


def cell(r, c):
    return r * N + c


def inside(pt, poly):
    """Point in convex polygon (corners in order)."""
    sign = 0
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        cross = (x1 - x0) * (pt[1] - y0) - (y1 - y0) * (pt[0] - x0)
        if abs(cross) < 1e-9:
            continue
        s = 1 if cross > 0 else -1
        if sign == 0:
            sign = s
        elif s != sign:
            return False
    return True


class Step:
    """One arrow step in grid coordinates: s = distance along the travel direction from the source frame edge."""

    def __init__(self, r0, c0, r1, c1, t, size):
        self.t, self.size = t, size
        self.pieces = O.arrow_pieces(N, cell(r0, c0), cell(r1, c1), t)
        self.horizontal = r0 == r1
        a0, a1 = (c0, c1) if self.horizontal else (r0, r1)
        self.d = 1.0 if a1 > a0 else -1.0
        self.adjacent = abs(a1 - a0) == 1
        self.axis = (r0 if self.horizontal else c0) * size + size / 2.0
        src_edge = (a0 + 1) * size if self.d > 0 else a0 * size
        self.a = src_edge - self.d * O.cell_inset()  # source frame edge (along)
        self.tgt_edge = a1 * size if self.d > 0 else (a1 + 1) * size
        self.lh = O.head_length(t)
        tip_depth = O.cell_inset() + (self.lh if self.adjacent else 0.0)
        self.tip = self.s_of(self.tgt_edge + self.d * tip_depth)
        self.end = self.tip - 0.5 * self.lh
        self.src, self.dst = cell(r0, c0), cell(r1, c1)

    def s_of(self, along):
        return self.d * (along - self.a)

    def sc(self, pt):
        """(s, signed distance from the axis) of a grid point."""
        along, cross = (pt[0], pt[1]) if self.horizontal else (pt[1], pt[0])
        return self.s_of(along), cross - self.axis

    def kind(self, k):
        return [p for p in self.pieces if p[1] == k]

    def polys(self, k):
        return [O.arrow_polygon(N, p, self.size) for p in self.kind(k)]


class ArrowGeometry(unittest.TestCase):
    def test_invalid_steps_draw_nothing(self):
        self.assertEqual(O.arrow_pieces(N, 7, 7, 4.0), [])
        self.assertEqual(O.arrow_pieces(N, cell(0, 0), cell(1, 1), 4.0), [])
        self.assertEqual(O.arrow_pieces(N, -1, 3, 4.0), [])
        self.assertEqual(O.arrow_pieces(N, 0, N * N, 4.0), [])
        self.assertEqual(O.arrow_pieces(0, 0, 1, 4.0), [])

    def each_step(self):
        for t in (2.0, 4.0, 7.0, 10.0):
            for size in SIZES:
                for st in STEPS:
                    yield (t, size, st), Step(*st, t, size)

    def test_line_is_one_solid_bar_from_frame_edge_to_head(self):
        for key, s in self.each_step():
            with self.subTest(step=key):
                spans = []
                for poly in s.polys(0):
                    pts = [s.sc(p) for p in poly]
                    ss = sorted(p[0] for p in pts)
                    cc = sorted(p[1] for p in pts)
                    self.assertAlmostEqual(cc[0], -s.t / 2.0, places=4)  # centred on the axis, thickness t
                    self.assertAlmostEqual(cc[-1], s.t / 2.0, places=4)
                    spans.append((ss[0], ss[-1]))
                spans.sort()
                self.assertAlmostEqual(spans[0][0], 0.0, places=4)  # starts on the source frame edge
                reach = spans[0][1]
                for lo, hi in spans[1:]:
                    self.assertLessEqual(lo, reach + EPS)  # no gap (pieces overlap by 1 unit at cell edges)
                    reach = max(reach, hi)
                self.assertAlmostEqual(reach, s.end, places=4)  # ends inside the head's core

    def test_pieces_sit_in_the_right_cells(self):
        for key, s in self.each_step():
            with self.subTest(step=key):
                self.assertTrue(all(int(p[0]) == s.dst for p in s.kind(1.0)))
                self.assertTrue(all(int(p[0]) == s.src for p in s.kind(2.0)))
                line_cells = [int(p[0]) for p in s.kind(0.0)]
                self.assertEqual(line_cells[0], s.src)
                if s.adjacent:
                    self.assertEqual(line_cells, [s.src, s.dst])
                else:
                    self.assertNotIn(s.dst, line_cells)
                    self.assertEqual(len(line_cells), 1 + int(round(abs(s.s_of(s.tgt_edge)) / s.size)))

    def test_dot_on_source_frame_edge(self):
        for key, s in self.each_step():
            with self.subTest(step=key):
                dots = s.kind(2.0)
                self.assertEqual(len(dots), 1)
                poly = s.polys(2.0)[0]
                cx = sum(p[0] for p in poly) / 4.0
                cy = sum(p[1] for p in poly) / 4.0
                c = s.sc((cx, cy))
                self.assertAlmostEqual(c[0], 0.0, places=4)
                self.assertAlmostEqual(c[1], 0.0, places=4)
                self.assertEqual(dots[0][5:], (s.t + 4.0, s.t + 4.0, 45.0))

    def test_head_points_along_the_step_and_hides_the_line_end(self):
        for key, s in self.each_step():
            with self.subTest(step=key):
                heads = s.kind(1.0)
                self.assertEqual(len(heads), 1)
                head = heads[0]
                self.assertEqual(head[5:7], (s.lh, s.lh))  # as wide as long
                tri = [s.sc(p) for p in O.head_triangle(head, s.size, N)]
                back_l, back_r, tip = tri
                self.assertAlmostEqual(tip[0], s.tip, places=4)  # tip on the axis, pointing along the step
                self.assertAlmostEqual(tip[1], 0.0, places=4)
                self.assertAlmostEqual(back_l[0], back_r[0], places=4)  # back edge across the axis
                self.assertAlmostEqual(back_l[1], -back_r[1], places=4)
                self.assertAlmostEqual(abs(back_l[1]), s.lh / 2.0, places=4)
                self.assertLess(back_l[0], s.tip)
                # the line ends inside the triangle, which is wider than the line there
                self.assertTrue(inside(self.to_grid(s, (s.end, s.t / 2.0)), O.head_triangle(head, s.size, N)))
                self.assertTrue(inside(self.to_grid(s, (s.end, -s.t / 2.0)), O.head_triangle(head, s.size, N)))

    def to_grid(self, s, q):
        along = s.a + s.d * q[0]
        cross = s.axis + q[1]
        return (along, cross) if s.horizontal else (cross, along)

    def test_tip_touches_target_frame_or_barbs_do_between_neighbours(self):
        for key, s in self.each_step():
            with self.subTest(step=key):
                frame_edge = s.s_of(s.tgt_edge + s.d * O.cell_inset())
                if s.adjacent:  # the barbs (back of the image) on the frame edge
                    self.assertAlmostEqual(s.tip - s.lh, frame_edge, places=4)
                else:
                    self.assertAlmostEqual(s.tip, frame_edge, places=4)

    def test_head_rotation(self):
        # the image points down; rotation clockwise on screen: right -90, down 0, left 90, up 180
        def angle(a, b):
            return [p[7] for p in O.arrow_pieces(N, a, b, 4.0) if p[1] == 1.0][0]
        self.assertEqual(angle(cell(2, 0), cell(2, 3)), -90.0)
        self.assertEqual(angle(cell(2, 3), cell(2, 0)), 90.0)
        self.assertEqual(angle(cell(0, 2), cell(4, 2)), 0.0)
        self.assertEqual(angle(cell(4, 2), cell(0, 2)), 180.0)

    def test_head_grows_with_thick_lines(self):
        self.assertEqual(O.head_length(1.0), 22.0)
        self.assertEqual(O.head_length(4.0), 22.0)
        self.assertEqual(O.head_length(10.0), 55.0)


class FrameGeometry(unittest.TestCase):
    def test_edges_and_cut_corners(self):
        c = O.chamfer()
        for t in range(1, 11):
            for box in (86.0, 114.0):
                with self.subTest(t=t, box=box):
                    polys = [O.polygon(*p[1:], box, box) for p in O.frame_pieces(float(t))]
                    frame = polys[:6]
                    self.assertEqual(frame[0], [(0.0, 0.0), (box - c, 0.0), (box - c, t), (0.0, t)])
                    self.assertEqual(frame[1], [(box - t, c), (box, c), (box, box), (box - t, box)])
                    self.assertEqual(frame[2], [(c, box - t), (box, box - t), (box, box), (c, box)])
                    self.assertEqual(frame[3], [(0.0, 0.0), (t, 0.0), (t, box - c), (0.0, box - c)])
                    # the diagonals' outer edges run exactly from cut corner to cut corner
                    self.assert_has_corners(frame[4], [(box - c, 0.0), (box, c)])
                    self.assert_has_corners(frame[5], [(0.0, box - c), (c, box)])

    def assert_has_corners(self, poly, want):
        for w in want:
            self.assertTrue(any(math.dist(p, w) < 1e-4 for p in poly), (poly, w))

    def test_accents_inside_the_frame(self):
        c = O.chamfer()
        for t in range(1, 11):
            for box in (86.0, 114.0):
                with self.subTest(t=t, box=box):
                    pieces = O.frame_pieces(float(t))
                    accents = [p for p in pieces if p[0] == 1.0]
                    self.assertEqual(len(accents), 6)
                    inner = c + t * math.sqrt(2.0)  # inner line of the diagonal stroke: x - y = box - inner
                    for p in accents:
                        for x, y in O.polygon(*p[1:], box, box):
                            self.assertGreater(x, t)
                            self.assertGreater(y, t)
                            self.assertLess(x, box - t)
                            self.assertLess(y, box - t)
                            self.assertLess(x - y, box - inner)
                            self.assertLess(y - x, box - inner)


if __name__ == "__main__":
    unittest.main()
