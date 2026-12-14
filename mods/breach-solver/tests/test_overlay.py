# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests for the overlay geometry (overlay_ref.py, mirror of BSArrowPieces / BSFramePieces /
BSFramePlacement / BSNumberBox).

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
SIZES = (100.0, 128.0)  # the arrows are anchored at cell edges: they must work for any cell size (2.51: 128)
FRAME_PCTS = (70, 88, 100)
THICK = (1.0, 2.0, 4.0, 6.0)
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

    def __init__(self, r0, c0, r1, c1, t, size, inset):
        self.t, self.size, self.inset = t, size, inset
        self.pieces = O.arrow_pieces(N, cell(r0, c0), cell(r1, c1), t, inset)
        self.horizontal = r0 == r1
        a0, a1 = (c0, c1) if self.horizontal else (r0, r1)
        self.d = 1.0 if a1 > a0 else -1.0
        self.adjacent = abs(a1 - a0) == 1
        self.axis = (r0 if self.horizontal else c0) * size + size / 2.0
        src_edge = (a0 + 1) * size if self.d > 0 else a0 * size
        self.a = src_edge - self.d * inset  # source frame edge (along)
        self.tgt_edge = a1 * size if self.d > 0 else (a1 + 1) * size
        self.lh = O.head_length(t)
        tip_depth = inset + (self.lh if self.adjacent else 0.0)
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
        self.assertEqual(O.arrow_pieces(N, 7, 7, 2.0, 7.0), [])
        self.assertEqual(O.arrow_pieces(N, cell(0, 0), cell(1, 1), 2.0, 7.0), [])
        self.assertEqual(O.arrow_pieces(N, -1, 3, 2.0, 7.0), [])
        self.assertEqual(O.arrow_pieces(N, 0, N * N, 2.0, 7.0), [])
        self.assertEqual(O.arrow_pieces(0, 0, 1, 2.0, 7.0), [])

    def each_step(self):
        for t in THICK:
            for pct in FRAME_PCTS:
                inset = O.inset_for(O.frame_side(pct))
                for size in SIZES:
                    for st in STEPS:
                        yield (t, pct, size, st), Step(*st, t, size, inset)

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
                self.assertAlmostEqual(spans[0][0], 0.0, places=4)  # the source piece starts on the frame edge
                spans.sort()
                # nothing reaches further back than the 0.5 overlap (frame size 100 %: frame edge = cell edge)
                self.assertGreaterEqual(spans[0][0], -0.5 - EPS)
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
                    # the line reaches into the target only when the frame is small (wide inset)
                    into_target = s.inset - 0.5 * s.lh > 0.0
                    self.assertEqual(s.dst in line_cells, into_target)
                    between = int(round(abs(s.s_of(s.tgt_edge)) / s.size))
                    self.assertEqual(len(line_cells), 1 + between + (1 if into_target else 0))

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
                self.assertEqual(dots[0][5:], (O.dot_size(s.t), O.dot_size(s.t), 0.0))  # the image is a diamond

    def test_head_points_along_the_step_and_hides_the_line_end(self):
        for key, s in self.each_step():
            with self.subTest(step=key):
                heads = s.kind(1.0)
                self.assertEqual(len(heads), 1)
                head = heads[0]
                self.assertEqual(head[5:7], (O.head_width(s.t), s.lh))
                tri = [s.sc(p) for p in O.head_triangle(head, s.size, N)]
                back_l, back_r, tip = tri
                self.assertAlmostEqual(tip[0], s.tip, places=4)  # tip on the axis, pointing along the step
                self.assertAlmostEqual(tip[1], 0.0, places=4)
                self.assertAlmostEqual(back_l[0], back_r[0], places=4)  # back edge across the axis
                self.assertAlmostEqual(back_l[1], -back_r[1], places=4)
                self.assertAlmostEqual(abs(back_l[1]), O.head_width(s.t) / 2.0, places=4)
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
                frame_edge = s.s_of(s.tgt_edge + s.d * s.inset)
                if s.adjacent:  # the back of the head on the frame edge
                    self.assertAlmostEqual(s.tip - s.lh, frame_edge, places=4)
                else:
                    self.assertAlmostEqual(s.tip, frame_edge, places=4)

    def test_head_rotation(self):
        # the image points down; rotation clockwise on screen: right -90, down 0, left 90, up 180
        def angle(a, b):
            return [p[7] for p in O.arrow_pieces(N, a, b, 2.0, 7.68) if p[1] == 1.0][0]
        self.assertEqual(angle(cell(2, 0), cell(2, 3)), -90.0)
        self.assertEqual(angle(cell(2, 3), cell(2, 0)), 90.0)
        self.assertEqual(angle(cell(0, 2), cell(4, 2)), 0.0)
        self.assertEqual(angle(cell(4, 2), cell(0, 2)), 180.0)

    def test_head_grows_with_thick_lines(self):
        self.assertEqual(O.head_length(1.0), 16.0)
        self.assertEqual(O.head_length(2.0), 16.0)
        self.assertEqual(O.head_length(6.0), 42.0)
        self.assertEqual(O.dot_size(1.0), 6.0)
        self.assertEqual(O.dot_size(4.0), 12.0)

    def test_endpoints_on_the_frames_of_a_128_grid(self):
        """On the real grid (128-unit cells) the dot sits on the source frame's edge and the tip on the
        target frame's edge, both measured from the cell centres with the frame's half side."""
        size = O.cell_pitch()
        for pct in FRAME_PCTS:
            side = O.frame_side(pct)
            inset = O.inset_for(side)
            for t in THICK:
                for st in STEPS:
                    with self.subTest(pct=pct, t=t, step=st):
                        s = Step(*st, t, size, inset)
                        r0, c0, r1, c1 = st
                        src_c = (c0 * size + size / 2.0, r0 * size + size / 2.0)
                        dst_c = (c1 * size + size / 2.0, r1 * size + size / 2.0)
                        poly = s.polys(2.0)[0]
                        dot = (sum(p[0] for p in poly) / 4.0, sum(p[1] for p in poly) / 4.0)
                        self.assertAlmostEqual(math.dist(dot, src_c), side / 2.0, places=4)
                        tip = O.head_triangle(s.kind(1.0)[0], size, N)[2]
                        want = side / 2.0 - (s.lh if s.adjacent else 0.0)
                        self.assertAlmostEqual(math.dist(tip, dst_c), want, places=4)


class FramePlacement(unittest.TestCase):
    def visible_box(self, size, side):
        """The frame image's visible square (texture margin removed) in a cell box size x size."""
        anchor, x, y, w, h = O.frame_placement(side)
        poly = O.polygon(anchor, x, y, w, h, 0.0, size, size)
        m = (w - side) / 2.0
        return poly[0][0] + m, poly[0][1] + m, poly[2][0] - m, poly[2][1] - m

    def test_frame_is_centred_on_the_cell(self):
        for pct in (50, 70, 88, 100):
            side = O.frame_side(pct)
            for size in SIZES:
                with self.subTest(pct=pct, size=size):
                    x0, y0, x1, y1 = self.visible_box(size, side)
                    self.assertAlmostEqual(x1 - x0, side, places=6)
                    self.assertAlmostEqual(y1 - y0, side, places=6)
                    self.assertAlmostEqual(x0, size - x1, places=6)  # same gap left and right
                    self.assertAlmostEqual(y0, size - y1, places=6)  # same gap top and bottom

    def test_frame_edge_is_where_the_arrows_meet_it(self):
        for pct in FRAME_PCTS:
            side = O.frame_side(pct)
            with self.subTest(pct=pct):
                x0, y0, _, _ = self.visible_box(O.cell_pitch(), side)
                self.assertAlmostEqual(x0, O.inset_for(side), places=6)
                self.assertAlmostEqual(y0, O.inset_for(side), places=6)

    def test_frame_encloses_the_hex_code_symmetrically(self):
        for pct in (70, 88, 100):
            side = O.frame_side(pct)
            inner = side / 2.0 - O.frame_stroke(side)
            with self.subTest(pct=pct):
                self.assertGreater(inner - O.HEX_HALF_W, 8.0)
                self.assertGreater(inner - O.HEX_HALF_H, 8.0)

    def test_frame_setting_range(self):
        self.assertEqual(O.frame_side(88), 0.88 * 128.0)
        self.assertEqual(O.frame_side(10), 64.0)
        self.assertEqual(O.frame_side(150), 128.0)


class NumberPlacement(unittest.TestCase):
    @staticmethod
    def glyphs(side, font, digits):
        cx, cy, w, h = O.number_box(side, font, digits)
        gw = digits * O.DIGIT_WIDTH * font
        gh = O.CAP_HEIGHT * font
        return cx - gw / 2.0, cy - gh / 2.0, cx + gw / 2.0, cy + gh / 2.0, w, h, gw, gh

    def test_never_over_the_hex_code(self):
        for pct in range(50, 201, 10):
            font = O.number_font(pct)
            for frame in (70, 80, 88, 100):
                for digits in (1, 2):
                    with self.subTest(pct=pct, frame=frame, digits=digits):
                        x0, y0, _, _, _, _, _, _ = self.glyphs(O.frame_side(frame), float(font), digits)
                        # bottom-right of the hex box: separated on both axes (not just one)
                        self.assertGreaterEqual(x0, O.HEX_HALF_W + 3.0 - 1e-9)
                        self.assertGreaterEqual(y0, O.HEX_HALF_H + 3.0 - 1e-9)

    def test_default_sits_in_the_corner_inside_the_frame(self):
        side = O.frame_side(88)
        inner = side / 2.0 - O.frame_stroke(side)
        for pct in (50, 80, 100, 120):
            with self.subTest(pct=pct):
                _, _, x1, y1, _, _, _, _ = self.glyphs(side, float(O.number_font(pct)), 1)
                self.assertLessEqual(x1, inner)
                self.assertLessEqual(y1, inner)
        # at 100 % it hugs the corner (4 units inside the stroke)
        _, _, x1, y1, _, _, _, _ = self.glyphs(side, 30.0, 1)
        self.assertAlmostEqual(x1, inner - 4.0, places=6)
        self.assertAlmostEqual(y1, inner - 4.0, places=6)

    def test_text_box_holds_the_glyphs(self):
        for pct in (50, 100, 200):
            font = float(O.number_font(pct))
            for digits in (1, 2):
                _, _, _, _, w, h, gw, gh = self.glyphs(O.frame_side(88), font, digits)
                self.assertGreater(w, gw)
                self.assertGreater(h, gh)

    def test_font_from_setting(self):
        self.assertEqual(O.number_font(100), 30)
        self.assertEqual(O.number_font(50), 15)
        self.assertEqual(O.number_font(200), 60)
        self.assertEqual(O.number_font(10), 15)
        self.assertEqual(O.number_font(110), 33)


class ClassicFrameGeometry(unittest.TestCase):
    """BSFramePieces: every piece is centred on the cell (anchor 4) with an explicit size, so the
    frame box is [0, side] x [0, side] when the piece's parent is side x side."""

    def frame_polys(self, side):
        return [(p[0], O.polygon(*p[1:], side, side)) for p in O.frame_pieces(side)]

    def test_all_centred(self):
        for side in (O.frame_side(70), O.frame_side(88), O.frame_side(100)):
            for p in O.frame_pieces(side):
                self.assertEqual(p[1], 4)

    def test_edges_and_cut_corners(self):
        for pct in (70, 80, 88, 100):
            side = O.frame_side(pct)
            u = side / (O.TEX_FRAME - 2.0 * O.TEX_MARGIN)
            t = max(O.CLASSIC_MIN_STROKE, O.TEX_STROKE * u)
            c = O.TEX_CHAMFER * u
            with self.subTest(pct=pct):
                frame = [poly for kind, poly in self.frame_polys(side) if kind == 0.0]
                self.assertEqual(len(frame), 6)
                self.assert_rect(frame[0], (0.0, 0.0), (side - c, t))  # top
                self.assert_rect(frame[1], (side - t, c), (side, side))  # right
                self.assert_rect(frame[2], (c, side - t), (side, side))  # bottom
                self.assert_rect(frame[3], (0.0, 0.0), (t, side - c))  # left
                # the diagonals' outer edges run exactly from cut corner to cut corner
                self.assert_has_corners(frame[4], [(side - c, 0.0), (side, c)])
                self.assert_has_corners(frame[5], [(0.0, side - c), (c, side)])

    def test_nothing_sticks_out(self):
        # 0.2.8/0.2.9: the bottom and right edges ran past each other (a "+" at the bottom right)
        for pct in (70, 88, 100):
            side = O.frame_side(pct)
            with self.subTest(pct=pct):
                for kind, poly in self.frame_polys(side):
                    for x, y in poly:
                        self.assertGreaterEqual(x, -EPS)
                        self.assertGreaterEqual(y, -EPS)
                        self.assertLessEqual(x, side + EPS)
                        self.assertLessEqual(y, side + EPS)
                    # and nothing beyond the cut corners
                    for x, y in poly:
                        self.assertLessEqual(x - y, side - O.TEX_CHAMFER * side / 252.0 + EPS)
                        self.assertLessEqual(y - x, side - O.TEX_CHAMFER * side / 252.0 + EPS)

    def test_bottom_right_corner_is_a_clean_l(self):
        side = O.frame_side(88)
        frame = [poly for kind, poly in self.frame_polys(side) if kind == 0.0]
        right, bottom = frame[1], frame[2]
        self.assertAlmostEqual(max(x for x, _ in bottom), side)
        self.assertAlmostEqual(max(y for _, y in right), side)
        self.assertAlmostEqual(max(x for x, _ in right), side)
        self.assertAlmostEqual(max(y for _, y in bottom), side)

    def assert_rect(self, poly, lo, hi):
        xs = [x for x, _ in poly]
        ys = [y for _, y in poly]
        self.assertAlmostEqual(min(xs), lo[0])
        self.assertAlmostEqual(min(ys), lo[1])
        self.assertAlmostEqual(max(xs), hi[0])
        self.assertAlmostEqual(max(ys), hi[1])

    def assert_has_corners(self, poly, want):
        for w in want:
            self.assertTrue(any(math.dist(p, w) < 1e-4 for p in poly), (poly, w))

    def test_accents_inside_the_frame_and_visible(self):
        for pct in (70, 88, 100):
            side = O.frame_side(pct)
            u = side / (O.TEX_FRAME - 2.0 * O.TEX_MARGIN)
            t = max(O.CLASSIC_MIN_STROKE, O.TEX_STROKE * u)
            c = O.TEX_CHAMFER * u
            with self.subTest(pct=pct):
                pieces = O.frame_pieces(side)
                accents = [p for p in pieces if p[0] == 1.0]
                self.assertEqual(len(accents), 6)
                inner = c + t * math.sqrt(2.0)  # inner line of the diagonal stroke: x - y = side - inner
                for p in accents:
                    self.assertGreaterEqual(min(p[4], p[5]), O.CLASSIC_MIN_ACCENT)  # at least 2 units thick
                    self.assertGreater(max(p[4], p[5]), 10.0)  # long enough to see
                    for x, y in O.polygon(*p[1:], side, side):
                        self.assertGreater(x, t)
                        self.assertGreater(y, t)
                        self.assertLess(x, side - t)
                        self.assertLess(y, side - t)
                        self.assertLess(x - y, side - inner)
                        self.assertLess(y - x, side - inner)

    def test_accents_follow_the_image(self):
        # the accent's centre line: TEX_ACCENT_INSET inside the outline, arms ending at TEX_ACCENT_ARM
        side = O.frame_side(88)
        u = side / (O.TEX_FRAME - 2.0 * O.TEX_MARGIN)
        d = O.TEX_ACCENT_INSET * u
        acc = [p for p in O.frame_pieces(side) if p[0] == 1.0]
        top, diag, right = acc[0], acc[1], acc[2]
        self.assertAlmostEqual(top[3], d - side / 2.0)  # centre line d below the top edge
        self.assertAlmostEqual(top[2] - top[4] / 2.0, side / 2.0 - O.TEX_ACCENT_ARM * side)  # arm start
        self.assertAlmostEqual(right[2], side / 2.0 - d)
        self.assertAlmostEqual(right[3] + right[5] / 2.0, O.TEX_ACCENT_ARM * side - side / 2.0)
        self.assertEqual(diag[6], 45.0)
        # point symmetry of the bottom-left accent
        for a, b in zip(acc[:3], acc[3:]):
            self.assertAlmostEqual(a[2], -b[2])
            self.assertAlmostEqual(a[3], -b[3])
            self.assertEqual(a[4:], b[4:])


class FillAndAtlasCheck(unittest.TestCase):
    def test_fill_opacity(self):
        self.assertAlmostEqual(O.fill_opacity(O.FILL_DEFAULT_PCT), 0.12)
        self.assertEqual(O.fill_opacity(0), 0.0)
        self.assertEqual(O.fill_opacity(-5), 0.0)
        self.assertEqual(O.fill_opacity(80), 0.5)
        # 0.2.10 is darker and more transparent than 0.2.9 (full color at 0.18)
        self.assertLess(O.FILL_BRIGHTNESS * O.fill_opacity(O.FILL_DEFAULT_PCT), 0.18)

    def test_atlas_check(self):
        n = O.ATLAS_CHECKS
        self.assertEqual(O.atlas_check_decision(True, 1, 1), 1)
        self.assertEqual(O.atlas_check_decision(True, 0, 3 * n), 1)
        self.assertEqual(O.atlas_check_decision(False, 1, 1), 0)
        self.assertEqual(O.atlas_check_decision(False, n - 1, n - 1), 0)
        self.assertEqual(O.atlas_check_decision(False, n, n), 2)
        # no image to ask: never falls back to the classic drawing, gives up after 3n checks
        self.assertEqual(O.atlas_check_decision(False, 0, 3 * n - 1), 0)
        self.assertEqual(O.atlas_check_decision(False, 0, 3 * n), 3)


if __name__ == "__main__":
    unittest.main()
