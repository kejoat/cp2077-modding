# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tests of the upgrade box layout in the cyberware tooltip (0.5.0, issue #168, UpgradeBox.reds).

Run from the repository root:
    python -I -m unittest discover -s mods/loot-and-crafting/tests
"""

from __future__ import annotations

import math
import os
import re
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from test_costs import code, func  # noqa: E402

# The game's widget (cyberware_tooltip_modules.inkwidget, itemCyberwareUpgrade), in its canvas coordinates.
FRAME = (10, 0, 665, 125)
CUT = 25  # cut corner at the lower right
TEXT_X, ICON, ICON_RIGHT, ICON_BOTTOM = 44, 64, 654, 119.5
AMOUNT_HEIGHT = 50
ROOM, FONT_MAX, FONT_MIN = 585.0, 30, 18

# Characters of LocKey#78455 with a two-digit level, per game language (2.50), and the width of one character in font
# heights: 0.46 measured for capitals on a screenshot of the English game, wider guesses for the other scripts.
LANGUAGES = {"pl": (55, .48), "it": (54, .46), "ru": (52, .55), "ua": (50, .55), "fr": (48, .46), "cs": (46, .48),
             "hu": (46, .48), "de": (45, .47), "es-es": (45, .46), "es-mx": (45, .46), "tr": (45, .48), "ar": (44, .45),
             "pt": (42, .47), "th": (40, .5), "en": (36, .46), "ko": (32, .85), "ja": (15, 1.0), "zh-cn": (15, 1.0),
             "zh-tw": (15, 1.0)}


def clamp(size):
    return max(FONT_MIN, min(FONT_MAX, size))


def guess(chars):
    return FONT_MAX if chars <= 0 else clamp(math.floor(ROOM / (chars * .5)))


def fitted(font, width):
    return font if width <= 0 else clamp(math.floor(font * ROOM / width))


def settle(chars, em, layout_delay=0):
    """LACMeasureBox: measure after the layout pass, correct, at most four passes. Returns (font, passes)."""
    font = guess(chars)
    for n in range(4):
        width = 0 if n < layout_delay else chars * em * font
        if n == 3:
            return font, n
        new = fitted(font, width)
        if n > 0:
            new = min(new, font)
        if width > 0 and new == font:
            return font, n
        font = new
    raise AssertionError


class Fit(unittest.TestCase):
    def test_every_language_fits_on_one_line(self):
        fonts = {}
        for lang, (chars, em) in LANGUAGES.items():
            for delay in (0, 1):
                font, _ = settle(chars, em, delay)
                self.assertLessEqual(chars * em * font, ROOM, lang)
            fonts[lang] = settle(chars, em)[0]
        self.assertEqual(len(fonts), 19)
        self.assertEqual(fonts["en"], 30)
        self.assertGreaterEqual(min(fonts.values()), 20)
        self.assertEqual(max(LANGUAGES, key=lambda x: LANGUAGES[x][0]), "pl")

    def test_bounds(self):
        self.assertEqual(guess(0), FONT_MAX)
        self.assertEqual(guess(500), FONT_MIN)
        self.assertEqual(fitted(24, 0), 24)  # not laid out yet


class Layout(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        src = func(code("UpgradeBox.reds"), "LACPlaceBox")
        nums = [tuple(float(x) for x in m) for m in re.findall(r"on \? LACVec2\((-?[\d.]+), (-?[\d.]+)\)", src)]
        cls.content, cls.amount = nums
        right, bottom = ICON_RIGHT + cls.content[0], ICON_BOTTOM + cls.content[1]
        cls.icon = (right - ICON, bottom - ICON, right, bottom)

    def test_icon_is_inside_the_frame_and_its_cut_corner(self):
        x0, y0, x1, y1 = self.icon
        self.assertGreater(x1, x0)
        self.assertGreaterEqual(FRAME[2] - x1, 16)
        self.assertGreaterEqual(FRAME[3] - y1, 8)
        self.assertGreaterEqual((FRAME[2] - x1) + (FRAME[3] - y1), CUT + 6)
        self.assertGreaterEqual(y0, 48)  # below the text line (its capitals end at about 47)

    def test_amount_is_left_of_the_icon_on_its_lower_edge(self):
        # both are right-aligned in the same panel; the amount sits above the icon there
        right = ICON_RIGHT + self.content[0] + self.amount[0]
        bottom = ICON_BOTTOM - ICON + self.content[1] + self.amount[1]
        self.assertLessEqual(right, self.icon[0] - 6)
        self.assertAlmostEqual(bottom, self.icon[3], delta=2)
        left = right - 4 * 23  # four digits at font 40
        eddies = TEXT_X + 48 + 52 + 7 * 21  # upgrade arrow, cash icon, "-" and six digits
        self.assertGreater(left, eddies + 40)

    def test_text_room_ends_inside_the_frame(self):
        self.assertLess(TEXT_X + ROOM, FRAME[2] - 30)


class Script(unittest.TestCase):
    def test_constants(self):
        src = code("UpgradeBox.reds")
        self.assertIn(f"LACBoxTextRoom() -> Float = {ROOM}", src)
        self.assertIn(f"LACBoxFontMax() -> Int32 = {FONT_MAX}", src)
        self.assertIn(f"LACBoxFontMin() -> Int32 = {FONT_MIN}", src)
        self.assertIn("return LACBoxFontClamp(FloorF(Cast<Float>(font) * LACBoxTextRoom() / width));", src)
        self.assertIn("return levelGate || feePct > 0 || components != 1.0 || componentsTier5 != 1.0;", src)
        show = func(src, "LACShowLevel")
        self.assertIn('title.SetText("LocKey#78455", params);', show)
        self.assertIn('params.AddNumber("int_0", level);', show)
        self.assertNotIn("SetWrapping", src)

    def test_everything_is_set_back(self):
        src = code("UpgradeBox.reds")
        place = func(src, "LACPlaceBox")
        self.assertEqual(place.count(": LACVec2(0.0, 0.0)"), 2)
        self.assertIn("inkEHorizontalAlign.Right : inkEHorizontalAlign.Center", place)
        show = func(src, "LACShowLevel")
        for prop, style in (("tintColor", "TooltipCWUpgrade.fontColor"), ("fontSize", "MainColors.ReadableSmall")):
            self.assertIn(f'title.BindProperty(n"{prop}", n"{style}");', show)
        reset = func(src, "LACResetBox")
        for frag in ("this.LACShowLevel(0);", "this.LACPlaceBox(false);", "title.SetTranslation(LACVec2(0.0, 0.0));",
                     "this.m_lacBoxRun += 1;"):
            self.assertIn(frag, reset)
        # every way out of UpdateData either lays the box out or resets it; the upgrade window keeps the game's layout
        update = func(code("CyberwareCosts.reds"), "UpdateData")
        self.assertEqual(update.count("this.LACResetBox();"), 2)
        self.assertEqual(update.count("this.LACLayoutBox("), 1)
        self.assertIn("!data.isUpgradeScreen", update)
        self.assertLess(update.index("wrappedMethod(data);"), update.index("this.LACResetBox();"))

    def test_measuring_is_bounded(self):
        body = func(code("UpgradeBox.reds"), "LACMeasureBox")
        self.assertIn("run != this.m_lacBoxRun", body)
        self.assertIn("pass < 3", body)
        self.assertIn("font = Min(font, this.m_lacBoxFont);", body)


if __name__ == "__main__":
    unittest.main()
