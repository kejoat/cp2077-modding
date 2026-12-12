# SPDX-License-Identifier: AGPL-3.0-or-later AND MIT
# Copyright (C) 2026 Johannes Skalla
# Portions derived from breach-protocol-autosolver, Copyright (c) 2021 Marcin Cichocki, MIT License
# (the Autosolver spec cases below are ported from src/core/solver/*.spec.ts; see THIRD_PARTY_NOTICES.md)
"""Tests for the reference solver.

Run from the repository root:
    python -I -m unittest discover -s mods/breach-solver/tests
"""

from __future__ import annotations

import json
import os
import random
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import solver_ref as S  # noqa: E402

ORACLE_LIMIT = 300_000  # max paths for the exhaustive oracle per board


def load(name):
    with open(os.path.join(HERE, "fixtures", name), encoding="utf-8") as f:
        return json.load(f)


AUTOSOLVER_BOARDS = load("autosolver-boards.json")["boards"]
AUTOSOLVER_SEQUENCES = load("autosolver-sequences.json")["entries"]
EDGE_CASES = load("edge-cases.json")["boards"]


def board_args(b):
    n = b["size"]
    grid = S.from_hex(b["grid"])
    daemons = [S.from_hex(d) for d in b["daemons"]]
    picks = [r * n + c for r, c in b.get("picks", [])]
    objective = S.OBJ_FASTEST if b.get("objective") == "fastest" else S.OBJ_WEIGHTED
    return dict(n=n, grid=grid, buffer_size=b["bufferSize"], daemons=daemons,
                weights=b.get("weights"), active=b.get("active"), objective=objective, picks=picks)


def run(args, **extra):
    kw = dict(args)
    kw.update(extra)
    return S.Solver(kw.pop("n"), kw.pop("grid"), kw.pop("buffer_size"), kw.pop("daemons"), **kw).run()


def result_score(args, r):
    k = len(args["daemons"])
    weights = args["weights"] or [1] * k
    active = args["active"] or [True] * k
    codes0 = [args["grid"][c] for c in args["picks"]]
    base, _ = S.eval_weight(codes0, args["daemons"], weights, active)
    if not r.found:
        return None
    return S.score_of(args["objective"], r.weight, base, len(r.path))


class SolverChecks(unittest.TestCase):
    def check_result(self, args, r, label):
        """The result is a valid path and its reported weight is real."""
        if not r.found:
            self.assertEqual(r.path, [], label)
            return
        self.assertTrue(S.path_is_valid(args["n"], args["picks"], r.path), label)
        self.assertLessEqual(len(args["picks"]) + len(r.path), args["buffer_size"], label)
        k = len(args["daemons"])
        codes = [args["grid"][c] for c in args["picks"] + r.path]
        w, m = S.eval_weight(codes, args["daemons"], args["weights"] or [1] * k, args["active"] or [True] * k)
        self.assertEqual((w, m), (r.weight, r.mask), label)

    def check_optimal(self, args, r, label):
        oracle, _ = S.brute_force(args["n"], args["grid"], args["buffer_size"], args["daemons"],
                                  weights=args["weights"], active=args["active"],
                                  objective=args["objective"], picks=args["picks"])
        self.assertEqual(result_score(args, r), oracle, label)


# --------------------------------------------------------------------------
# Autosolver port (specs ported from src/core/solver/*.spec.ts)
# --------------------------------------------------------------------------

class TestAutosolverPort(unittest.TestCase):
    def test_find_overlap(self):
        cases = [("121", "345", "121345"), ("222", "2211", "22211"), ("2211", "111", "22111"),
                 ("123", "345", "12345"), ("543", "321", "54321")]
        for s1, s2, expected in cases:
            self.assertEqual("".join(S.autosolver.find_overlap(s1, s2)), expected)

    def test_daemon_parse(self):
        d = S.autosolver.parse_daemons([["1C", "1C"], ["55", "7A"]])
        self.assertTrue(all(not x.is_child and not x.children for x in d))
        d1, d2 = S.autosolver.parse_daemons([["1C", "55", "BD"], ["55", "BD"]])
        self.assertEqual(d1.get_parts(), [d1, d2])
        self.assertTrue(d2.is_child)
        d1, d2, d3, d4, d5 = S.autosolver.parse_daemons(
            [["55", "55", "55"], ["55"], ["BD", "FF"], ["BD", "FF", "55"], ["55", "55"]])
        self.assertEqual(d1.get_parts(), [d1, d2, d5])
        self.assertEqual(d4.get_parts(), [d4, d2, d3])
        self.assertTrue(d2.is_child and not d2.children)
        self.assertTrue(d3.is_child and not d3.children)
        self.assertTrue(d5.is_child and not d5.children)

    def test_sequence_breaks(self):
        A = S.autosolver
        seq = A.Sequence.from_permutation(A.parse_daemons([["1C", "1C"], ["55", "7A"]]))
        self.assertEqual(seq.breaks, [0, 2])
        seq = A.Sequence.from_permutation(A.parse_daemons([["1C", "1C"], ["1C", "7A"], ["BD", "BD"]]))
        self.assertEqual(seq.breaks, [0, 3])
        d1, d2, d3 = A.parse_daemons([["BD", "BD", "BD"], ["BD", "1C", "BD"], ["BD", "BD"]])
        self.assertTrue(d3.is_child)
        self.assertEqual(A.Sequence.from_permutation([d1, d2]).breaks, [0])

    def test_sequence_factory_index_hierarchy(self):
        for entry in AUTOSOLVER_SEQUENCES:
            raw = entry["rawData"]
            seqs = list(S.autosolver.get_sequences(raw["daemons"], raw["bufferSize"]))
            exp = entry["expected"]
            self.assertEqual([list(s.value) for s in seqs], exp["sequences"], entry["description"])
            self.assertEqual([sorted(s.indexes) for s in seqs], [sorted(i) for i in exp["indexes"]],
                             entry["description"])

    def test_sequence_factory_focus_hierarchy(self):
        daemons = [["1C", "1C"], ["55", "7A", "BD"], ["1C", "7A", "7A"]]
        hierarchy = [float("inf"), 1, 2]  # FocusHierarchyProvider(0, IndexHierarchyProvider)
        seqs = list(S.autosolver.get_sequences(daemons, 5, hierarchy))
        self.assertEqual([sorted(s.indexes) for s in seqs], [[0, 2], [0, 2], [0, 1], [0, 1], [0], [2], [1]])
        self.assertEqual([list(s.value) for s in seqs], [
            ["1C", "1C", "7A", "7A"], ["1C", "7A", "7A", "1C", "1C"], ["55", "7A", "BD", "1C", "1C"],
            ["1C", "1C", "55", "7A", "BD"], ["1C", "1C"], ["1C", "7A", "7A"], ["55", "7A", "BD"]])

    def test_solves_registry_boards(self):
        """breach-protocol.spec.ts: every board is solved with dfs and bfs."""
        for b in AUTOSOLVER_BOARDS:
            for strategy in ("dfs", "bfs"):
                r = S.autosolver.Breach(b["grid"], b["bufferSize"], b["daemons"], strategy).solve()
                self.assertIsNotNone(r, b["name"])
                self.assertLessEqual(len(r["path"]), b["bufferSize"], b["name"])
                for part in r["sequence"].parts:
                    self.assertTrue(S.contains(r["resolved"], part.value), (b["name"], strategy))

    def test_three_base_cases(self):
        grid = ["55", "55", "1C", "55", "1C", "E9", "55", "55", "1C"]
        g = S.autosolver.Breach(grid, 5, [], "bfs")
        for s in (["55", "55", "E9"], ["55", "E9", "1C"], ["E9", "55", "55"]):
            seq = S.autosolver.Sequence(s, S.autosolver.parse_daemons([s]))
            r = g.result(seq, g.bfs(seq))
            self.assertLessEqual(len(r["path"]), 5)
            self.assertTrue(S.contains(r["resolved"], tuple(s)))


# --------------------------------------------------------------------------
# Game rules
# --------------------------------------------------------------------------

class TestRules(unittest.TestCase):
    def test_naive_matcher(self):
        self.assertTrue(S.daemon_done([1, 2, 3], [2, 3]))
        self.assertTrue(S.daemon_done([1, 1, 2], [1, 2]))  # restart on the first symbol
        self.assertFalse(S.daemon_done([1, 1, 1, 2], [1, 1, 2]))  # substring, but the naive matcher fails
        self.assertTrue(S.daemon_done([0, 1, 1, 2], [1, 1, 2]))
        self.assertFalse(S.daemon_done([1, 3, 2], [1, 2]))
        self.assertTrue(S.daemon_done([4], [4]))

    def test_naive_matcher_implies_substring(self):
        rng = random.Random(7)
        for _ in range(3000):
            codes = [rng.randrange(3) for _ in range(rng.randrange(1, 9))]
            d = [rng.randrange(3) for _ in range(rng.randrange(1, 4))]
            if S.daemon_done(codes, d):
                self.assertTrue(S.contains(codes, d))

    def test_lines(self):
        self.assertEqual(S.line_cells(5, 0, -1), [0, 1, 2, 3, 4])
        self.assertEqual(S.line_cells(5, 1, 3), [3, 8, 13, 18, 23])
        self.assertEqual(S.line_cells(5, 2, 13), [10, 11, 12, 13, 14])
        self.assertTrue(S.path_is_valid(5, [], [0, 20, 21, 11]))  # tutorial (0,0) (4,0) (4,1) (2,1)
        self.assertFalse(S.path_is_valid(5, [], [5]))  # first pick must be in row 0
        self.assertFalse(S.path_is_valid(5, [], [0, 1]))  # second pick must be in the column
        self.assertFalse(S.path_is_valid(5, [], [0, 10, 0]))  # cells are used once


# --------------------------------------------------------------------------
# The solver
# --------------------------------------------------------------------------

class TestAutosolverBoards(SolverChecks):
    def test_boards(self):
        self.assertEqual(len(AUTOSOLVER_BOARDS), 44)
        checked = 0
        for b in AUTOSOLVER_BOARDS:
            args = board_args(b)
            r = run(args)
            label = b["name"]
            self.assertTrue(r.found, label)
            self.assertTrue(r.optimal, label)
            self.check_result(args, r, label)
            # at least as many daemons as the Autosolver's own (hierarchy-ranked) answer
            a = S.autosolver.Breach(b["grid"], b["bufferSize"], b["daemons"], "dfs").solve()
            k = len(args["daemons"])
            aw, _ = S.eval_weight([args["grid"][c] for c in a["path"]], args["daemons"], [1] * k, [True] * k)
            self.assertGreaterEqual(r.weight, aw, label)
            if S.leaf_estimate(args["n"], args["buffer_size"]) <= ORACLE_LIMIT:
                self.check_optimal(args, r, label)
                checked += 1
        self.assertGreaterEqual(checked, 20)

    def test_node_counts_stay_small(self):
        for b in AUTOSOLVER_BOARDS:
            r = run(board_args(b))
            self.assertLess(r.nodes, 20_000, b["name"])


class TestEdgeCases(SolverChecks):
    def test_expected(self):
        for b in EDGE_CASES:
            args = board_args(b)
            r = run(args)
            label = b["name"]
            self.check_result(args, r, label)
            exp = b["expected"]
            if exp is None:
                self.assertFalse(r.found, label)
            else:
                self.assertTrue(r.found, label)
                self.assertEqual((r.weight, len(r.path)), (exp["weight"], exp["picks"]), label)
            if S.leaf_estimate(args["n"], args["buffer_size"], len(args["picks"])) <= 2_000_000 and args["n"] <= 6:
                self.check_optimal(args, r, label)


class TestSlicing(unittest.TestCase):
    def test_sliced_equals_one_shot(self):
        for b in AUTOSOLVER_BOARDS + EDGE_CASES:
            args = board_args(b)
            full = run(args)
            for budget in (1, 7, 50):
                kw = dict(args)
                s = S.Solver(kw.pop("n"), kw.pop("grid"), kw.pop("buffer_size"), kw.pop("daemons"), **kw)
                steps = 0
                while not s.step(budget):
                    steps += 1
                    self.assertLess(steps, 1_000_000)
                r = s.result
                self.assertEqual((r.found, r.path, r.weight, r.mask, r.nodes),
                                 (full.found, full.path, full.weight, full.mask, full.nodes), b["name"])

    def test_node_cap(self):
        b = next(x for x in AUTOSOLVER_BOARDS if x["name"] == "registry-2560x1440/4")
        r = run(board_args(b), max_nodes=100)
        self.assertFalse(r.optimal)
        self.assertLessEqual(r.nodes, 100 + 64)  # the cap is checked between steps


def random_board(rng, n, symbols):
    return [rng.randrange(symbols) for _ in range(n * n)]


class TestRandomAgainstOracle(SolverChecks):
    """Property test: random small boards, every objective, fresh and resumed."""

    def test_random(self):
        rng = random.Random(20261212)
        cases = 0
        while cases < 240:
            n = rng.choice((5, 6, 7))
            buffer_size = rng.randint(4, 8)
            picks = []
            if rng.random() < 0.3:
                # resume from a random valid partial path
                grid = random_board(rng, n, rng.randint(4, 6))
                prev = -1
                for k in range(rng.randint(1, 3)):
                    options = [c for c in S.line_cells(n, k, prev) if c not in picks]
                    prev = rng.choice(options)
                    picks.append(prev)
            else:
                grid = random_board(rng, n, rng.randint(4, 6))
            if S.leaf_estimate(n, buffer_size, len(picks)) > 60_000:
                continue
            k = rng.randint(1, 4)
            symbols = max(grid) + 1
            daemons = [[rng.randrange(symbols) for _ in range(rng.randint(2, 4))] for _ in range(k)]
            if rng.random() < 0.2 and k > 1:
                daemons[1] = daemons[0][1:] + [rng.randrange(symbols)]  # force overlaps
            weights = [rng.choice((1, 10)) for _ in range(k)] if rng.random() < 0.3 else None
            active = [rng.random() > 0.15 for _ in range(k)] if rng.random() < 0.2 else None
            objective = S.OBJ_FASTEST if rng.random() < 0.25 else S.OBJ_WEIGHTED
            args = dict(n=n, grid=grid, buffer_size=buffer_size, daemons=daemons, weights=weights,
                        active=active, objective=objective, picks=picks)
            r = run(args)
            label = repr(args)
            self.assertTrue(r.optimal, label)
            self.check_result(args, r, label)
            self.check_optimal(args, r, label)
            cases += 1


if __name__ == "__main__":
    unittest.main()
