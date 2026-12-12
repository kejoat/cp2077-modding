# SPDX-License-Identifier: AGPL-3.0-or-later AND MIT
# Copyright (C) 2026 Johannes Skalla
# Portions derived from breach-protocol-autosolver, Copyright (c) 2021 Marcin Cichocki, MIT License
# (see THIRD_PARTY_NOTICES.md for the full MIT text)
"""Reference implementation of the breach-solver algorithm (stdlib only).

Two parts:

1. ``autosolver``: a faithful port of the Breach Protocol Autosolver core
   (``src/core/solver/``: overlap.ts, daemon.ts, combination-store.ts,
   sequence.ts, sequence-factory.ts, breach-protocol.ts). Used as a baseline
   in the tests.
2. ``Solver``: the algorithm from DESIGN.md section 4, which
   ``r6/scripts/BreachSolver/Solver.reds`` mirrors step by step (same target
   order, same tie-breaks, same node counting). It reuses the Autosolver ideas
   (overlap merge, Heap's permutations, child daemons, tail/breaks search) and
   extends them: every overlap length, fillers ("wildcards") at breaks,
   weighted scoring, iterative deepening on the plan length, a sliced
   explicit-stack DFS and resuming from a partly entered buffer.

Board model: a flat list ``grid`` of n*n symbol ids (cell = row * n + col),
row 0 at the top. Pick k (0-based, counted over the whole breach) is in row 0
for k == 0, in the column of the previous pick for odd k, and in the row of
the previous pick for even k. Cells are used once.

Daemon matching (``daemon_done``) models the game as a "naive" matcher: on a
wrong symbol the progress resets, and the symbol counts as a new start if it
equals the first symbol of the daemon. This is never more permissive than
substring matching, so a plan that passes it also passes substring matching.
Which one the game uses in 2.x is unverified (see DESIGN.md).
"""

from __future__ import annotations

import math
from collections import deque

HEX_CODES = ("E9", "1C", "BD", "55", "7A", "FF")  # Autosolver order; symbol id = index

OBJ_WEIGHTED = 0  # MostDaemons and PreferCategory: (weight, -picks)
OBJ_FASTEST = 1  # (at least one daemon, -picks, weight)

MAX_DAEMONS = 8  # more distinct daemons are cut (highest weight first)
MAX_BUFFER = 30  # wildcard positions are an Int32 bit set


def from_hex(codes):
    return [HEX_CODES.index(c) for c in codes]


def contains(hay, needle) -> bool:
    return index_of(hay, needle) >= 0


def index_of(hay, needle, last=False) -> int:
    hay, needle = tuple(hay), tuple(needle)
    n, m = len(hay), len(needle)
    rng = range(n - m, -1, -1) if last else range(0, n - m + 1)
    for i in rng:
        if hay[i:i + m] == needle:
            return i
    return -1


# --------------------------------------------------------------------------
# 1. Faithful port of the Autosolver core (MIT, see header)
# --------------------------------------------------------------------------

class autosolver:  # namespace
    """Port of breach-protocol-autosolver src/core/solver (v2.12.0)."""

    @staticmethod
    def find_overlap(s1, s2):
        """overlap.ts findOverlap: merge with the largest overlap only."""
        s1, s2 = tuple(s1), tuple(s2)
        n = len(s1)
        i = min(len(s1), len(s2))
        while True:
            i -= 1  # JS: while (--i)
            if i == 0:
                break
            if s1[n - i:n] == s2[0:i]:
                return s1 + s2[i:]
        return s1 + s2

    @staticmethod
    def permutate(combination):
        """sequence-factory.ts permutate: Heap's algorithm (iterative)."""
        combination = list(combination)
        length = len(combination)
        c = [0] * length
        i = 1
        yield list(combination)
        while i < length:
            if c[i] < i:
                k = c[i] if i % 2 else 0
                combination[i], combination[k] = combination[k], combination[i]
                c[i] += 1
                i = 1
                yield list(combination)
            else:
                c[i] = 0
                i += 1

    class Daemon:
        def __init__(self, value, index):
            self.value = tuple(value)
            self.index = index
            self.parents = []
            self.children = []

        @property
        def is_child(self):
            return len(self.parents) > 0

        def has(self, child):
            return child in self.children

        def add_child(self, child):
            if self.is_child:
                raise ValueError("Child daemon cannot have children.")
            if self not in child.parents:
                child.parents.append(self)
            if child not in self.children:
                self.children.append(child)

        def get_parts(self):
            return [self] + self.children if self.children else [self]

    @staticmethod
    def parse_daemons(raw):
        """daemon.ts Daemon.parse."""
        daemons = [autosolver.Daemon(d, i) for i, d in enumerate(raw)]
        for d1 in daemons:
            for d2 in daemons:
                if d1 is d2:
                    continue
                if contains(d1.value, d2.value) and not d1.is_child:
                    d1.add_child(d2)
        return daemons

    class Sequence:
        def __init__(self, value, permutation):
            self.value = tuple(value)
            self.permutation = list(permutation)

        def __len__(self):
            return len(self.value)

        @property
        def parts(self):
            seen, out = set(), []
            for d in self.permutation:
                for p in d.get_parts():
                    if p.index not in seen:
                        seen.add(p.index)
                        out.append(p)
            return out

        @property
        def indexes(self):
            return [d.index for d in self.parts]

        @property
        def breaks(self):
            spans = []
            for d in self.permutation:
                start = index_of(self.value, d.value)
                spans.append((start, start + len(d.value) - 1))
            out = []
            for i, (start, _end) in enumerate(spans):
                prev_end = spans[i - 1][1] if i > 0 else -1
                if start > prev_end:
                    out.append(start)
            return out

        @staticmethod
        def from_permutation(permutation, max_len=math.inf):
            value = permutation[0].value
            for i in range(1, len(permutation)):
                value = autosolver.find_overlap(value, permutation[i].value)
                if len(value) > max_len:
                    return None
            return autosolver.Sequence(value, permutation)

    class CombinationStore:
        def __init__(self, hierarchy):
            entries = sorted(enumerate(hierarchy), key=lambda e: e[1])  # stable, like V8
            self.store = {1 << k: index for k, (index, _v) in enumerate(entries)}

        @property
        def max(self):
            return sum(self.store.keys())

        def get_combination(self, strength):
            powers = []
            n = strength
            while n:
                power = 1 << (n.bit_length() - 1)
                powers.insert(0, power)
                n -= power
            return [self.store[p] for p in powers]

    @staticmethod
    def get_sequences(raw_daemons, buffer_size, hierarchy=None, immediate=False):
        """sequence-factory.ts SequenceFactory.getSequences."""
        daemons = autosolver.parse_daemons(raw_daemons)
        if hierarchy is None:
            hierarchy = list(range(len(raw_daemons)))  # IndexHierarchyProvider
        store = autosolver.CombinationStore(hierarchy)
        registry = set()
        m = store.max
        while m:  # while (max--)
            m -= 1
            combination = store.get_combination(m + 1)
            ds = [daemons[i] for i in combination]
            ds = [d1 for d1 in ds if not (d1.is_child and any(d2.has(d1) for d2 in ds))]
            batch = []
            for perm in autosolver.permutate(ds):
                seq = autosolver.Sequence.from_permutation(perm, buffer_size)
                if seq is None or seq.value in registry:
                    continue
                registry.add(seq.value)
                if immediate:
                    yield seq
                else:
                    batch.append(seq)
            if not immediate:
                yield from sorted(batch, key=len)

    class Breach:
        """breach-protocol.ts BreachProtocol (grid as flat symbol list)."""

        def __init__(self, grid, buffer_size, daemons, strategy="dfs", hierarchy=None):
            self.grid = list(grid)
            self.size = math.isqrt(len(self.grid))
            self.buffer_size = buffer_size
            self.daemons = [tuple(d) for d in daemons]
            self.strategy = strategy
            self.hierarchy = hierarchy
            self.over_max = buffer_size > 9  # BUFFER_SIZE_MAX
            n = self.size
            rows = [[r * n + c for c in range(n)] for r in range(n)]
            cols = [[r * n + c for r in range(n)] for c in range(n)]
            self.units = {s: (rows[s // n], cols[s % n]) for s in range(n * n)}

        def solve(self):
            for seq in autosolver.get_sequences(self.daemons, self.buffer_size, self.hierarchy):
                raw = self.dfs(seq) if self.strategy == "dfs" else self.bfs(seq)
                if raw:
                    return self.result(seq, raw)
            return None

        def result(self, seq, raw_path):
            resolved = [self.grid[s] for s in raw_path]
            end = max(index_of(resolved, d.value) + len(d.value) for d in seq.parts)
            path = raw_path[:end]
            return {"sequence": seq, "raw_path": raw_path, "path": path,
                    "resolved": tuple(self.grid[s] for s in path)}

        def initial_queue(self, t):
            out = []
            for s in self.units[0][0]:
                match = self.grid[s] == t[0]
                out.append((t[1:] if match else t, [s]))
            return out

        def find_new_tail(self, tail, square, seq):
            value = self.grid[square]
            if value == tail[0]:
                return tail[1:]
            index = index_of(seq.value, tail, last=True)
            if index in seq.breaks:
                return tail
            if value == seq.value[0]:
                return seq.value[1:]
            return seq.value

        def next_squares(self, path, tail, seq):
            square = path[0]
            unit = self.units[square][len(path) % 2]
            return [([s] + path, self.find_new_tail(tail, s, seq)) for s in unit if s not in path]

        def dfs(self, seq):
            for tail, path in self.initial_queue(seq.value):
                r = self.run_dfs(seq, path, tail)
                if r:
                    return r
            return None

        def run_dfs(self, seq, path, tail):
            if self.buffer_size - len(path) < len(tail):
                return None
            if not tail:
                return list(reversed(path))
            for new_path, new_tail in self.next_squares(path, tail, seq):
                r = self.run_dfs(seq, new_path, new_tail)
                if r:
                    return r
            return None

        def bfs(self, seq):
            queue = deque((path, tail) for tail, path in self.initial_queue(seq.value))
            while queue:
                if self.over_max and len(queue) > 2000:
                    items = sorted(queue, key=lambda e: len(e[1]))
                    queue = deque(items[:math.ceil(len(items) / 2)])
                path, tail = queue.popleft()
                if not tail:
                    return list(reversed(path))
                if self.buffer_size - len(path) < len(tail):
                    continue
                queue.extend(self.next_squares(path, tail, seq))
            return None


# --------------------------------------------------------------------------
# 2. Game rules shared by the solver and the oracle
# --------------------------------------------------------------------------

def daemon_done(codes, daemon) -> bool:
    """Naive matcher (see module doc). True if the daemon is uploaded."""
    progress = 0
    for ch in codes:
        if ch == daemon[progress]:
            progress += 1
            if progress == len(daemon):
                return True
        elif ch == daemon[0]:
            progress = 1
        else:
            progress = 0
    return False


def eval_weight(codes, daemons, weights, active):
    """Returns (total weight, bit mask) of the active daemons uploaded by codes."""
    total, mask = 0, 0
    for i, d in enumerate(daemons):
        if active[i] and len(d) > 0 and daemon_done(codes, d):
            total += weights[i]
            mask |= 1 << i
    return total, mask


def line_cells(n, k, prev):
    """Cells of the line for pick k (global index) given the previous cell."""
    if k == 0:
        return [c for c in range(n)]
    if k % 2 == 1:
        col = prev % n
        return [r * n + col for r in range(n)]
    row = prev // n
    return [row * n + c for c in range(n)]


def path_is_valid(n, picks, path) -> bool:
    full = list(picks) + list(path)
    if len(set(full)) != len(full):
        return False
    for k, cell in enumerate(full):
        if not 0 <= cell < n * n:
            return False
        if cell not in line_cells(n, k, full[k - 1] if k else -1):
            return False
    return True


def score_of(objective, weight, base, picks):
    """Comparable score; None when the plan uploads nothing new."""
    if weight <= base:
        return None
    if objective == OBJ_FASTEST:
        return (1, -picks, weight)
    return (weight, -picks)


# --------------------------------------------------------------------------
# 3. The solver (mirrored by Solver.reds)
# --------------------------------------------------------------------------

class Result:
    def __init__(self):
        self.found = False
        self.path = []  # new cells to pick, in order
        self.weight = 0  # total weight after the plan (includes daemons already done)
        self.mask = 0  # daemons uploaded after the plan (indices into the input list)
        self.optimal = True  # False when the node cap was hit
        self.nodes = 0

    def __repr__(self):
        return (f"Result(found={self.found}, path={self.path}, weight={self.weight}, "
                f"mask={self.mask:#x}, optimal={self.optimal}, nodes={self.nodes})")


# phases
PH_INIT, PH_GEN, PH_SORT, PH_SEARCH, PH_DONE = range(5)


class Solver:
    """Sliced solver. Call ``step(budget)`` until it returns True."""

    def __init__(self, n, grid, buffer_size, daemons, weights=None, active=None,
                 objective=OBJ_WEIGHTED, picks=(), max_nodes=1_500_000):
        self.n = n
        self.grid = list(grid)
        self.buffer = min(buffer_size, MAX_BUFFER)
        self.daemons = [list(d) for d in daemons]
        k = len(self.daemons)
        self.weights = list(weights) if weights is not None else [1] * k
        self.active = list(active) if active is not None else [True] * k
        self.objective = objective
        self.picks = list(picks)
        self.codes = [self.grid[c] for c in self.picks]
        self.max_nodes = max_nodes
        self.result = Result()
        self.phase = PH_INIT
        self.best_found = False
        self.best_weight = 0
        self.best_len = 0
        self.best_path = []
        self.best_mask = 0

    # ---- public ----

    def step(self, budget):
        """Runs up to ``budget`` nodes. Returns True when finished."""
        self.slice_left = budget
        while self.phase != PH_DONE and self.slice_left > 0:
            if self.result.nodes >= self.max_nodes:
                self.result.optimal = False
                self.finish_best()  # best plan so far, if any
                break
            if self.phase == PH_INIT:
                self.init()
            elif self.phase == PH_GEN:
                self.gen_step()
            elif self.phase == PH_SORT:
                self.sort_variants()
            elif self.phase == PH_SEARCH:
                self.search_step()
        return self.phase == PH_DONE

    def run(self):
        while not self.step(1 << 30):
            pass
        return self.result

    # ---- helpers ----

    def count_node(self):
        self.result.nodes += 1
        self.slice_left -= 1

    def finish(self):
        self.phase = PH_DONE

    # ---- phase INIT ----

    def init(self):
        self.p = len(self.picks)
        self.room = self.buffer - self.p  # picks left
        self.base_weight, self.base_mask = eval_weight(
            self.codes, self.daemons, self.weights, self.active)
        # remaining daemons, unique by sequence, highest weight first (stable)
        order = [i for i in range(len(self.daemons))
                 if self.active[i] and len(self.daemons[i]) > 0
                 and not (self.base_mask >> i) & 1]
        order.sort(key=lambda i: -self.weights[i])
        uniq = []
        for i in order:
            if all(self.daemons[j] != self.daemons[i] for j in uniq):
                uniq.append(i)
        self.uniq = uniq[:MAX_DAEMONS]
        m = len(self.uniq)
        # parent[a] = bit set of b where daemon a is a substring of daemon b
        self.parents = [0] * m
        for a in range(m):
            for b in range(m):
                if a != b and contains(self.daemons[self.uniq[b]], self.daemons[self.uniq[a]]):
                    self.parents[a] |= 1 << b
        # variants: X0 symbols, wildcard bit set, bound (intended weight)
        self.v_syms, self.v_wild, self.v_weight = [], [], []
        self.gen_mask = 0
        self.gen_m = m
        self.perm_active = False
        if self.room <= 0 or m == 0:
            self.finish()
            return
        self.phase = PH_GEN

    # ---- phase GEN: subsets x Heap's permutations x overlaps ----

    def gen_step(self):
        if not self.perm_active:
            self.gen_mask += 1
            if self.gen_mask >= (1 << self.gen_m):
                self.phase = PH_SORT
                return
            members = [b for b in range(self.gen_m) if (self.gen_mask >> b) & 1]
            if any(self.parents[a] & self.gen_mask for a in members):
                return  # a child together with one of its parents: implied, skip
            self.cur_bound = self.intended_weight(members)
            self.perm = members
            self.perm_c = [0] * len(members)
            self.perm_i = 1
            self.perm_active = True
            self.emit_permutation()
            return
        # Heap's algorithm, one permutation per call
        length = len(self.perm)
        while self.perm_i < length:
            i = self.perm_i
            if self.perm_c[i] < i:
                k = self.perm_c[i] if i % 2 else 0
                self.perm[i], self.perm[k] = self.perm[k], self.perm[i]
                self.perm_c[i] += 1
                self.perm_i = 1
                self.emit_permutation()
                return
            self.perm_c[i] = 0
            self.perm_i += 1
        self.perm_active = False

    def intended_weight(self, members):
        """Base weight plus every remaining daemon contained in a member.

        Upper bound for any plan built from this subset (see DESIGN.md
        "Implementation notes"): a plan that uploads a set S is generated from
        the subset S minus its children, whose bound is exactly weight(S).
        """
        w = self.base_weight
        for i in range(len(self.daemons)):
            if (not self.active[i] or len(self.daemons[i]) == 0
                    or (self.base_mask >> i) & 1):
                continue
            for b in members:
                if contains(self.daemons[self.uniq[b]], self.daemons[i]):
                    w += self.weights[i]
                    break
        return w

    def emit_permutation(self):
        self.count_node()
        first = self.daemons[self.uniq[self.perm[0]]]
        if len(first) > self.buffer:
            return
        # depth-first over overlap choices: largest overlap first
        stack = [(list(first), 1, 1)]  # (string, next member, break bit set)
        while stack:
            t, nxt, brk = stack.pop()
            if nxt == len(self.perm):
                self.emit_target(t, brk)
                continue
            d = self.daemons[self.uniq[self.perm[nxt]]]
            options = []
            for o in range(min(len(t), len(d) - 1), -1, -1):
                if o == 0 or t[len(t) - o:] == d[:o]:
                    merged = t + d[o:]
                    if len(merged) <= self.buffer:
                        nbrk = brk | (1 << len(t)) if o == 0 else brk
                        options.append((merged, nxt + 1, nbrk))
            stack.extend(reversed(options))  # pop largest overlap first

    def emit_target(self, t, brk):
        self.count_node()
        # overlap the target with the suffix of the codes entered so far
        for o in range(min(len(self.codes), len(t) - 1), -1, -1):
            if o > 0 and self.codes[len(self.codes) - o:] != t[:o]:
                continue
            x0 = t[o:]
            if len(x0) > self.room:
                continue
            self.v_syms.append(x0)
            self.v_wild.append(brk >> o)
            self.v_weight.append(self.cur_bound)

    # ---- phase SORT: weight desc, length asc, generation order (stable) ----

    def sort_variants(self):
        self.count_node()
        count = len(self.v_syms)
        self.order = sorted(range(count), key=lambda v: (-self.v_weight[v], len(self.v_syms[v])))
        if count == 0:
            self.finish()
            return
        # search state
        self.cls_start = 0
        self.cls_end = self.class_end(0)
        self.level = len(self.v_syms[self.order[0]]) if self.objective == OBJ_WEIGHTED else 1
        self.vi = 0
        self.dfs_active = False
        self.phase = PH_SEARCH

    def class_end(self, start):
        w = self.v_weight[self.order[start]]
        end = start
        while end < len(self.order) and self.v_weight[self.order[end]] == w:
            end += 1
        return end

    # ---- phase SEARCH ----

    def search_step(self):
        if self.dfs_active:
            self.dfs_run()
            return
        if self.objective == OBJ_WEIGHTED:
            self.next_weighted()
        else:
            self.next_fastest()

    def next_weighted(self):
        """Branch and bound over classes of equal bound, shortest plans first."""
        if self.cls_start >= len(self.order):
            self.finish_best()
            return
        bound = self.v_weight[self.order[self.cls_start]]
        if self.best_found and bound < self.best_weight:
            self.finish_best()  # no plan in this or a later class can be better
            return
        if self.level > self.room or (self.best_found and bound == self.best_weight
                                      and self.level >= self.best_len):
            self.cls_start = self.cls_end  # next class
            if self.cls_start < len(self.order):
                self.cls_end = self.class_end(self.cls_start)
                self.level = len(self.v_syms[self.order[self.cls_start]])
            self.vi = 0
            return
        idx = self.cls_start + self.vi
        if idx >= self.cls_end or len(self.v_syms[self.order[idx]]) > self.level:
            self.vi = 0
            self.level += 1
            return
        self.vi += 1
        self.dfs_begin(self.order[idx], self.level)

    def next_fastest(self):
        """Shortest plan first; within one length, the highest weight."""
        if self.level > self.room:
            self.finish_best()
            return
        if self.vi >= len(self.order):
            if self.best_found:
                self.finish_best()
                return
            self.vi = 0
            self.level += 1
            return
        v = self.order[self.vi]
        if self.best_found and self.v_weight[v] <= self.best_weight:
            self.finish_best()
            return
        self.vi += 1
        if len(self.v_syms[v]) <= self.level:
            self.dfs_begin(v, self.level)

    def finish_best(self):
        if self.best_found:
            r = self.result
            r.found = True
            r.path = list(self.best_path)
            r.weight = self.best_weight
            r.mask = self.best_mask
        self.finish()

    # ---- the DFS (explicit stack) ----

    def dfs_begin(self, v, length):
        self.cur_v = v
        self.cur_len = length
        self.d = 0
        n = self.n
        self.used = [False] * (n * n)
        for c in self.picks:
            self.used[c] = True
        self.path = [0] * length
        self.it = [0] * (length + 1)
        self.jj = [0] * (length + 1)
        self.ww = [0] * (length + 1)
        self.ww[0] = length - len(self.v_syms[v])
        self.dfs_active = True

    def line_cell(self, d, idx):
        n = self.n
        k = self.p + d
        if k == 0:
            return idx
        prev = self.path[d - 1] if d > 0 else self.picks[self.p - 1]
        if k % 2 == 1:
            return idx * n + prev % n
        return (prev // n) * n + idx

    def dfs_run(self):
        syms = self.v_syms[self.cur_v]
        wild = self.v_wild[self.cur_v]
        n2 = 2 * self.n
        while self.slice_left > 0:
            d = self.d
            if self.it[d] >= n2:
                if d == 0:
                    self.dfs_active = False  # exhausted, not found
                    return
                self.d = d - 1
                self.used[self.path[d - 1]] = False
                continue
            idx = self.it[d]
            self.it[d] = idx + 1
            cell = self.line_cell(d, idx >> 1)
            if self.used[cell]:
                continue
            j = self.jj[d]
            w = self.ww[d]
            if idx & 1 == 0:
                if j >= len(syms) or self.grid[cell] != syms[j]:
                    continue
                nj, nw = j + 1, w
            else:
                if w <= 0 or not (wild >> j) & 1:
                    continue
                nj, nw = j, w - 1
            self.count_node()
            self.path[d] = cell
            if d + 1 == self.cur_len:
                if self.leaf():
                    return
                continue
            self.used[cell] = True
            self.d = d + 1
            self.it[d + 1] = 0
            self.jj[d + 1] = nj
            self.ww[d + 1] = nw

    def leaf(self):
        """Scores a complete plan. Returns True to stop this DFS early."""
        codes = self.codes + [self.grid[c] for c in self.path]
        weight, mask = eval_weight(codes, self.daemons, self.weights, self.active)
        if weight > self.base_weight:
            better = (not self.best_found or weight > self.best_weight
                      or (weight == self.best_weight and self.cur_len < self.best_len))
            if better:
                self.best_found = True
                self.best_weight = weight
                self.best_len = self.cur_len
                self.best_path = list(self.path)
                self.best_mask = mask
        if weight >= self.v_weight[self.cur_v]:
            self.dfs_active = False  # the bound is reached: nothing better here
            return True
        return False  # e.g. the naive matcher rejects this layout: keep searching


def solve(n, grid, buffer_size, daemons, **kw) -> Result:
    return Solver(n, grid, buffer_size, daemons, **kw).run()


# --------------------------------------------------------------------------
# 4. Exhaustive oracle (tests only)
# --------------------------------------------------------------------------

def brute_force(n, grid, buffer_size, daemons, weights=None, active=None,
                objective=OBJ_WEIGHTED, picks=()):
    """Best score over every valid path, or None. No pruning."""
    k = len(daemons)
    weights = list(weights) if weights is not None else [1] * k
    active = list(active) if active is not None else [True] * k
    picks = list(picks)
    codes0 = [grid[c] for c in picks]
    base, _ = eval_weight(codes0, daemons, weights, active)
    used = set(picks)
    best = [None, None]
    path = []

    def rec(prev):
        kk = len(picks) + len(path)
        if path:
            w, _ = eval_weight(codes0 + [grid[c] for c in path], daemons, weights, active)
            s = score_of(objective, w, base, len(path))
            if s is not None and (best[0] is None or s > best[0]):
                best[0], best[1] = s, list(path)
        if kk >= buffer_size:
            return
        for cell in line_cells(n, kk, prev):
            if cell in used:
                continue
            used.add(cell)
            path.append(cell)
            rec(cell)
            path.pop()
            used.discard(cell)

    rec(picks[-1] if picks else -1)
    return best[0], best[1]


def leaf_estimate(n, buffer_size, picks=0):
    """Upper bound on the number of paths the oracle visits."""
    return n * (n - 1) ** max(0, buffer_size - picks - 1)
