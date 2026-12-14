# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference of the overlay geometry in r6/scripts/BreachSolver/Overlay.reds.

``frame_placement``, ``number_box``, ``frame_pieces``, ``arrow_pieces`` and
``atlas_check_decision`` mirror BSFramePlacement, BSNumberBox, BSFramePieces,
BSArrowPieces and BSAtlasCheckDecision line by line, the other functions the
constants around them. A frame piece is (kind,
anchor, x, y, w, h, angle), an arrow piece (cell, kind, anchor, x, y, w, h,
angle); kind 1 of an arrow is the arrowhead (a triangle pointing down before
rotation, w x h visible), kind 2 the dot (a diamond, w = h = its diagonal). Anchor codes are inkEAnchor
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


def cell_pitch():
    return 128.0


def frame_side(pct):
    return cell_pitch() * min(100.0, max(50.0, float(pct))) / 100.0


def inset_for(side):
    return (cell_pitch() - side) / 2.0


TEX_FRAME = 256.0
TEX_MARGIN = 2.0
TEX_STROKE = 6.0
TEX_CHAMFER = 28.0
TEX_ACCENT = 4.0
TEX_ACCENT_INSET = 16.0
TEX_ACCENT_ARM = 0.29
HEAD_IMAGE_SCALE = 64.0 / 60.0
DOT_IMAGE_SCALE = 32.0 / 30.0


def frame_stroke(side):
    return TEX_STROKE * side / (TEX_FRAME - 2.0 * TEX_MARGIN)


def chamfer_for(side):
    return TEX_CHAMFER * side / (TEX_FRAME - 2.0 * TEX_MARGIN)


def frame_placement(side):
    img = side * TEX_FRAME / (TEX_FRAME - 2.0 * TEX_MARGIN)
    return (4, 0.0, 0.0, img, img)


def number_font(pct):
    p = min(200.0, max(50.0, float(pct)))
    return int(30.0 * p / 100.0 + 0.5)


HEX_HALF_W = 30.0
HEX_HALF_H = 23.0
DIGIT_WIDTH = 0.55
CAP_HEIGHT = 0.72


def number_box(side, font, digits):
    nd = max(1, digits)
    gw = nd * DIGIT_WIDTH * font
    gh = CAP_HEIGHT * font
    inner = side / 2.0 - frame_stroke(side) - 4.0
    gap = 3.0
    cx = max(inner - gw / 2.0, HEX_HALF_W + gap + gw / 2.0)
    cy = max(inner - gh / 2.0, HEX_HALF_H + gap + gh / 2.0)
    return (cx, cy, gw + 0.5 * font, 1.5 * font)


def head_length(t):
    return max(16.0, 7.0 * t)


def head_width(t):
    return 1.15 * head_length(t)


def dot_size(t):
    return max(6.0, 3.0 * t)


CLASSIC_MIN_STROKE = 1.5
CLASSIC_MIN_ACCENT = 2.0


def frame_pieces(side):
    """BSFramePieces: the classic frame of visible side `side`, centred on the cell (anchor 4)."""
    out = []
    u = side / (TEX_FRAME - 2.0 * TEX_MARGIN)
    t = max(CLASSIC_MIN_STROKE, TEX_STROKE * u)
    c = TEX_CHAMFER * u
    h = side / 2.0
    k = 0.35355339 * t
    diag = 1.41421356 * c
    out.append((0.0, 4, -c / 2.0, -h + t / 2.0, side - c, t, 0.0))
    out.append((0.0, 4, h - t / 2.0, c / 2.0, t, side - c, 0.0))
    out.append((0.0, 4, c / 2.0, h - t / 2.0, side - c, t, 0.0))
    out.append((0.0, 4, -h + t / 2.0, -c / 2.0, t, side - c, 0.0))
    out.append((0.0, 4, h - c / 2.0 - k, -h + c / 2.0 + k, diag, t, 45.0))
    out.append((0.0, 4, -h + c / 2.0 + k, h - c / 2.0 - k, diag, t, 45.0))
    d = TEX_ACCENT_INSET * u
    ta = max(CLASSIC_MIN_ACCENT, TEX_ACCENT * u)
    arm = TEX_ACCENT_ARM * side
    p1x = side - arm
    p2x = side - c - 1.41421356 * d + d
    p3x = side - d
    p3y = c + 1.41421356 * d - d
    p4y = arm
    ax, ay = (p1x + p2x) / 2.0 - h, d - h
    bx, by = (p2x + p3x) / 2.0 - h, (d + p3y) / 2.0 - h
    blen = 1.41421356 * (p3x - p2x) + 0.41421356 * ta
    cx, cy = p3x - h, (p3y + p4y) / 2.0 - h
    out.append((1.0, 4, ax, ay, p2x - p1x, ta, 0.0))
    out.append((1.0, 4, bx, by, blen, ta, 45.0))
    out.append((1.0, 4, cx, cy, ta, p4y - p3y, 0.0))
    out.append((1.0, 4, -ax, -ay, p2x - p1x, ta, 0.0))
    out.append((1.0, 4, -bx, -by, blen, ta, 45.0))
    out.append((1.0, 4, -cx, -cy, ta, p4y - p3y, 0.0))
    return out


# ---- fill and atlas check (BSFill*, BSAtlasCheckDecision) ----

FILL_BRIGHTNESS = 0.5
FILL_DEFAULT_PCT = 12


def fill_opacity(pct):
    return min(50.0, max(0.0, float(pct))) / 100.0


ATLAS_CHECKS = 6


def atlas_check_decision(loaded, tries, ticks):
    """0 check again, 1 loaded, 2 not loaded (classic), 3 no images ever drawn (keep the images)."""
    if loaded:
        return 1
    if tries >= ATLAS_CHECKS:
        return 2
    if ticks >= 3 * ATLAS_CHECKS:
        return 3
    return 0


def edge_anchor(fx, fy):
    if fx > 0.5:
        return 5
    if fx < -0.5:
        return 3
    if fy > 0.5:
        return 7
    return 1


def arrow_pieces(n, from_cell, to_cell, t, inset):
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
    dot = dot_size(t)
    out.append((from_cell, 2.0, src_anchor, -fx * inset, -fy * inset, dot, dot, 0.0))
    tip_x, tip_y = fx * tip_depth, fy * tip_depth
    angle = 0.0
    if horizontal:
        angle = -90.0 * d
    elif d < 0.0:
        angle = 180.0
    out.append((to_cell, 1.0, tgt_anchor, tip_x - fx * lh / 2.0, tip_y - fy * lh / 2.0, head_width(t), lh, angle))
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
    """The arrowhead's visible triangle in grid coordinates: back corners and tip. The piece's
    w x h is the visible triangle (the image adds its texture margin): back edge across the top,
    tip at the bottom middle, before rotation."""
    cell, _, anchor, x, y, w, h, angle = piece
    r, c = divmod(int(cell), n)
    ax, ay = anchor_point(anchor, size, size)
    cx, cy = c * size + ax + x, r * size + ay + y
    a = math.radians(angle)
    ca, sa = math.cos(a), math.sin(a)
    out = []
    for dx, dy in ((-w / 2.0, -h / 2.0), (w / 2.0, -h / 2.0), (0.0, h / 2.0)):
        out.append((cx + dx * ca - dy * sa, cy + dx * sa + dy * ca))
    return out
