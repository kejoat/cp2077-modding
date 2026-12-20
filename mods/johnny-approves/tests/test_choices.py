# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Checks the choice table (Choices.reds) and that docs/CHOICES.md says the same.

Run: python -m unittest discover -s mods/johnny-approves/tests
"""
import os
import re
import unittest

MOD = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SCRIPTS = os.path.join(MOD, "r6", "scripts", "JohnnyApproves")

EFFECTS = {"good": (1, 0), "bad": (-1, 0), "needed": (0, 1), "blocks": (0, -1),
           "good + needed": (1, 1), "bad + blocks": (-1, -1)}
# Listed only to tell them apart from a marked node with the same answers.
DECOYS = {("q306_10_finale", 3370), ("q306_10_finale", 5451)}


def read(*parts):
    with open(os.path.join(MOD, *parts), encoding="utf-8") as fh:
        return fh.read()


def table():
    """{(scene, node): (fact, [(id, relation, ending), ...])}, {scene: [path, ...]}"""
    nodes, files = {}, {}
    scene = None
    text = read("r6", "scripts", "JohnnyApproves", "Choices.reds")
    for m in re.finditer(r't\.File\("(\w+)",([^;]*)\);|t\.Node\((\d+)(?:, n"(\w+)")?\)([^;]*);', text):
        if m.group(1):
            scene = m.group(1)
            files[scene] = re.findall(r'"([^"]+)"', m.group(2))
        else:
            key = (scene, int(m.group(3)))
            assert key not in nodes, key
            nodes[key] = (m.group(4), [(int(i), int(r), int(e)) for i, r, e in
                                       re.findall(r"\.Opt\((\d+)ul, (-?\d), (-?\d)\)", m.group(5))])
    return nodes, files


class ChoiceTable(unittest.TestCase):
    def setUp(self):
        self.nodes, self.files = table()

    def test_every_row_is_parsed(self):
        text = read("r6", "scripts", "JohnnyApproves", "Choices.reds")
        self.assertEqual(len(self.nodes), text.count("t.Node("))
        self.assertEqual(sum(len(o) for _, o in self.nodes.values()), text.count(".Opt("))

    def test_nodes_are_sane(self):
        for key, (_, opts) in self.nodes.items():
            ids = [o[0] for o in opts]
            self.assertEqual(len(ids), len(set(ids)), key)
            self.assertTrue(all(0 < i < 2 ** 64 for i in ids), key)
            self.assertTrue(all(abs(r) <= 1 and abs(e) <= 1 for _, r, e in opts), key)
            marked = any(r or e for _, r, e in opts)
            self.assertEqual(marked, key not in DECOYS, key)

    def test_an_id_has_one_effect_per_scene(self):
        seen = {}
        for (scene, node), (_, opts) in self.nodes.items():
            for i, r, e in opts:
                self.assertEqual(seen.setdefault((scene, i), (r, e)), (r, e), (scene, node, i))

    def test_paths_have_a_language_slot(self):
        for scene, paths in self.files.items():
            self.assertTrue(paths, scene)
            for p in paths:
                self.assertRegex(p, r"^(base|ep1)\\\\localization\\\\\*\\\\subtitles\\\\[\w\\]+\\\\" + scene + r"\.json$")
                self.assertEqual(p, p.lower())

    def test_rooftop_blocks_need_the_friend_fact(self):
        for (scene, node), (fact, opts) in self.nodes.items():
            blocks_only = any((r, e) == (0, -1) for _, r, e in opts)
            self.assertEqual(fact, "sq032_johnny_friend" if blocks_only else None, (scene, node))

    def test_document_lists_the_same(self):
        doc, scene = {}, None
        for line in read("docs", "CHOICES.md").splitlines():
            m = re.match(r"Scene `(\w+)\.scene`", line)
            if m:
                scene = m.group(1)
            m = re.match(r"\| (\d+) \| (\d+) of (\d+) \| `(\d+)` \| ([\w+ ]+) \|", line)
            if m:
                doc[scene, int(m.group(1)), int(m.group(2)), int(m.group(3)), int(m.group(4))] = EFFECTS[m.group(5)]
        code = {(s, n, k + 1, len(opts), i): (r, e) for (s, n), (_, opts) in self.nodes.items()
                for k, (i, r, e) in enumerate(opts) if r or e}
        self.assertEqual(doc, code)

    def test_readme_counts(self):
        marked = sum(1 for _, o in self.nodes.values() for _, r, e in o if r or e)
        self.assertIn(f"{marked} options in {len(self.nodes) - len(DECOYS)} dialogue lists", read("README.md"))


class Hooks(unittest.TestCase):
    def test_only_wraps(self):
        for f in os.listdir(SCRIPTS):
            self.assertNotIn("@replaceMethod", read("r6", "scripts", "JohnnyApproves", f), f)


if __name__ == "__main__":
    unittest.main()
