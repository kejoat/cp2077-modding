# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Reference of the arrow geometry in r6/scripts/BreachSolver/Overlay.reds.

``arrow_pieces`` mirrors BSArrowPieces line by line: it returns one tuple
(cell, x, y, width, height, angle) per rectangle, in the cell's own
coordinates (x/y = top-left of the unrotated rectangle, rotation about its
centre, angle in degrees clockwise on screen). Keep it in sync with the .reds.
"""

from __future__ import annotations


def arrow_pieces(n, from_cell, to_cell, w, h, gap_x, gap_y, t):
    out = []
    if n <= 0 or from_cell < 0 or to_cell < 0 or from_cell >= n * n or to_cell >= n * n or from_cell == to_cell:
        return out
    r0, c0 = divmod(from_cell, n)
    r1, c1 = divmod(to_cell, n)
    horizontal = r0 == r1
    if not horizontal and c0 != c1:
        return out
    a0, a1, fixed, size, gap, cross = r0, r1, c0, h, gap_y, w
    if horizontal:
        a0, a1, fixed, size, gap, cross = c0, c1, r0, w, gap_x, h
    d = -1.0 if a1 < a0 else 1.0
    pitch = size + gap
    inset = 0.25 * size
    start_g = a0 * pitch + size / 2.0 + d * inset
    tip_g = a1 * pitch + size / 2.0 - d * inset
    end_g = tip_g - d * t / 2.0
    lo, hi = min(start_g, end_g), max(start_g, end_g)
    for k in range(min(a0, a1), max(a0, a1) + 1):
        base = k * pitch
        x0 = max(lo, base - gap / 2.0)
        x1 = min(hi, base + size + gap / 2.0)
        if x1 - x0 > 0.01:
            if horizontal:
                out.append((fixed * n + k, x0 - base, cross / 2.0 - t / 2.0, x1 - x0, t, 0.0))
            else:
                out.append((k * n + fixed, cross / 2.0 - t / 2.0, x0 - base, t, x1 - x0, 0.0))
    arm_len = max(3.0 * t, 0.18 * size)
    tip = tip_g - a1 * pitch
    half = 0.35355339 * arm_len
    target = fixed * n + a1 if horizontal else a1 * n + fixed
    for s in (-1.0, 1.0):
        ca = tip - d * half
        cc = cross / 2.0 + s * half
        angle = 45.0 if -d * s > 0.0 else -45.0
        if horizontal:
            out.append((target, ca - arm_len / 2.0, cc - t / 2.0, arm_len, t, angle))
        else:
            out.append((target, cc - arm_len / 2.0, ca - t / 2.0, arm_len, t, angle))
    return out


def to_grid(n, piece, w, h, gap_x, gap_y):
    """Piece rectangle in grid coordinates: (x0, y0, x1, y1, angle)."""
    cell, x, y, pw, ph, angle = piece
    r, c = divmod(int(cell), n)
    ox, oy = c * (w + gap_x), r * (h + gap_y)
    return (ox + x, oy + y, ox + x + pw, oy + y + ph, angle)
