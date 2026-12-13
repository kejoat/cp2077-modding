# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference of the overlay geometry in r6/scripts/BreachSolver/Overlay.reds.

``frame_pieces`` and ``arrow_pieces`` mirror BSFramePieces and BSArrowPieces
line by line. A frame piece is (kind, anchor, x, y, w, h, angle), an arrow
piece (cell, kind, anchor, x, y, w, h, angle); kind 1 of an arrow is the
arrowhead image (the game's `arrow_down_bg`, pointing down before rotation). Anchor codes are inkEAnchor
values: 0..8 points, 9..11 fill horizontally (top, centre, bottom), 12..14
fill vertically (left, centre, right). Point anchors: x/y = offset of the
rectangle's centre from the anchor point, rotated by angle degrees clockwise
on screen (y down) about its centre. Fill anchors: x/y = margins before/after
along the fill axis, w or h = thickness.

``polygon`` turns a piece into its four corners inside a parent box of size
W x H, so the tests can check the shapes for any cell size. Keep this file in
sync with the .reds.
"""

from __future__ import annotations

import math


def cell_inset():
    return 7.0


def chamfer():
    return 12.0


def head_length(t):
    return max(22.0, 5.5 * t)


def frame_pieces(t):
    out = []
    c = chamfer()
    k = 0.35355339 * t
    diag = 1.41421356 * c
    out.append((0.0, 9, 0.0, c, 0.0, t, 0.0))
    out.append((0.0, 14, c, 0.0, t, 0.0, 0.0))
    out.append((0.0, 11, c, 0.0, 0.0, t, 0.0))
    out.append((0.0, 12, 0.0, c, t, 0.0, 0.0))
    out.append((0.0, 2, -(c / 2.0 + k), c / 2.0 + k, diag, t, 45.0))
    out.append((0.0, 6, c / 2.0 + k, -(c / 2.0 + k), diag, t, 45.0))
    ta = max(2.0, 0.5 * t)
    dd = t + 3.0
    e = max(2.0, c - 0.58578644 * dd)
    a = 16.0
    ed = 1.41421356 * e + 0.5 * ta
    out.append((1.0, 2, -(dd + e + a / 2.0), dd, a, ta, 0.0))
    out.append((1.0, 2, -(dd + e / 2.0), dd + e / 2.0, ed, ta, 45.0))
    out.append((1.0, 2, -dd, dd + e + a / 2.0, ta, a, 0.0))
    out.append((1.0, 6, dd, -(dd + e + a / 2.0), ta, a, 0.0))
    out.append((1.0, 6, dd + e / 2.0, -(dd + e / 2.0), ed, ta, 45.0))
    out.append((1.0, 6, dd + e + a / 2.0, -dd, a, ta, 0.0))
    return out


def edge_anchor(fx, fy):
    if fx > 0.5:
        return 5
    if fx < -0.5:
        return 3
    if fy > 0.5:
        return 7
    return 1


def arrow_pieces(n, from_cell, to_cell, t):
    out = []
    if n <= 0 or from_cell < 0 or to_cell < 0 or from_cell >= n * n or to_cell >= n * n or from_cell == to_cell:
        return out
    r0, c0 = divmod(from_cell, n)
    r1, c1 = divmod(to_cell, n)
    horizontal = r0 == r1
    if not horizontal and c0 != c1:
        return out
    a0, a1, fixed = r0, r1, c0
    if horizontal:
        a0, a1, fixed = c0, c1, r0
    step, d = (-1, -1.0) if a1 < a0 else (1, 1.0)
    fx, fy = (d, 0.0) if horizontal else (0.0, d)
    inset = cell_inset()
    lh = head_length(t)
    line_end = 0.5 * lh
    adjacent = abs(a1 - a0) == 1
    tip_depth = inset + lh if adjacent else inset
    src_anchor = edge_anchor(fx, fy)
    tgt_anchor = edge_anchor(-fx, -fy)
    ov = 0.5
    end_depth = tip_depth - line_end

    length = inset + ov
    mid = (ov - inset) / 2.0
    if horizontal:
        out.append((from_cell, 0.0, src_anchor, fx * mid, 0.0, length, t, 0.0))
    else:
        out.append((from_cell, 0.0, src_anchor, 0.0, fy * mid, t, length, 0.0))
    k = a0 + step
    while k != a1:
        near, far = -ov, -ov
        if k + step == a1 and end_depth < 0.0:
            far = -end_depth
        m1, m2 = (far, near) if step < 0 else (near, far)
        if horizontal:
            out.append((fixed * n + k, 0.0, 10, m1, m2, 0.0, t, 0.0))
        else:
            out.append((k * n + fixed, 0.0, 13, m1, m2, t, 0.0, 0.0))
        k += step
    if end_depth > 0.0:
        tl = end_depth + ov
        tm = (end_depth - ov) / 2.0
        if horizontal:
            out.append((to_cell, 0.0, tgt_anchor, fx * tm, 0.0, tl, t, 0.0))
        else:
            out.append((to_cell, 0.0, tgt_anchor, 0.0, fy * tm, t, tl, 0.0))
    dot = t + 4.0
    out.append((from_cell, 2.0, src_anchor, -fx * inset, -fy * inset, dot, dot, 45.0))
    tip_x, tip_y = fx * tip_depth, fy * tip_depth
    angle = 0.0
    if horizontal:
        angle = -90.0 * d
    elif d < 0.0:
        angle = 180.0
    out.append((to_cell, 1.0, tgt_anchor, tip_x - fx * lh / 2.0, tip_y - fy * lh / 2.0, lh, lh, angle))
    return out


# ---- turning pieces into shapes (test helpers, not mirrored) ----

def anchor_point(code, w, h):
    """Anchor point of a point anchor (0..8) in a parent box w x h."""
    col, row = code % 3, code // 3
    return (col * w / 2.0, row * h / 2.0)


def polygon(anchor, x, y, pw, ph, angle, w, h):
    """Corners (clockwise from top-left before rotation) of a piece in a parent box w x h."""
    if anchor >= 9:
        if anchor <= 11:
            x0, x1 = x, w - y
            y0 = {9: 0.0, 10: h / 2.0 - ph / 2.0, 11: h - ph}[anchor]
            y1 = y0 + ph
        else:
            y0, y1 = x, h - y
            x0 = {12: 0.0, 13: w / 2.0 - pw / 2.0, 14: w - pw}[anchor]
            x1 = x0 + pw
        return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    ax, ay = anchor_point(anchor, w, h)
    cx, cy = ax + x, ay + y
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    pts = []
    for dx, dy in ((-pw / 2.0, -ph / 2.0), (pw / 2.0, -ph / 2.0), (pw / 2.0, ph / 2.0), (-pw / 2.0, ph / 2.0)):
        pts.append((cx + dx * ca - dy * sa, cy + dx * sa + dy * ca))
    return pts


def arrow_polygon(n, piece, size):
    """An arrow piece's corners in grid coordinates; cells of size x size, no gaps (the 2.51 grid)."""
    cell, _, anchor, x, y, pw, ph, angle = piece
    r, c = divmod(int(cell), n)
    return [(c * size + px, r * size + py) for px, py in polygon(anchor, x, y, pw, ph, angle, size, size)]


def head_triangle(piece, size, n):
    """The head image's triangle in grid coordinates: back corners and tip. `arrow_down_bg` is
    44 x 38 texels (2.51 texture): a triangle pointing down, its back edge at texel row 4,
    with two short barbs at the back corners above that row."""
    cell, _, anchor, x, y, w, h, angle = piece
    r, c = divmod(int(cell), n)
    ax, ay = anchor_point(anchor, size, size)
    cx, cy = c * size + ax + x, r * size + ay + y
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    sx, sy = w / 44.0, h / 38.0
    out = []
    for px, py in ((0.0, 4.0 * sy), (w, 4.0 * sy), (22.0 * sx, h)):
        dx, dy = px - w / 2.0, py - h / 2.0
        out.append((cx + dx * ca - dy * sa, cy + dx * sa + dy * ca))
    return out
