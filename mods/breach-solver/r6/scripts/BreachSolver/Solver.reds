// SPDX-License-Identifier: AGPL-3.0-or-later AND MIT
// Copyright (C) 2026 Johannes Skalla
// Portions derived from breach-protocol-autosolver, Copyright (c) 2021 Marcin Cichocki, MIT License
// (see THIRD_PARTY_NOTICES.md for the full MIT text)
//
// Pure solver: arrays in, path out. Mirrors tests/solver_ref.py (class Solver)
// step by step: same target order, same tie-breaks, same node counting.
// Board: flat grid of n*n symbol ids, cell = row * n + col, row 0 at the top.
// Pick k is in row 0 (k == 0), in the column of the previous pick (k odd) or in
// its row (k even). The search runs in slices (Step) with an explicit stack.

module BreachSolver

enum BSObjective {
  Weighted = 0,
  Fastest = 1,
}

public class Solver {
  // limits
  private let m_maxDaemons: Int32;
  private let m_maxBuffer: Int32;
  private let m_pow2: array<Int32>;

  // input
  private let m_n: Int32;
  private let m_grid: array<Int32>;
  private let m_buffer: Int32;
  private let m_objective: BSObjective;
  private let m_maxNodes: Int32;
  private let m_dSyms: array<Int32>;
  private let m_dOff: array<Int32>;
  private let m_dLen: array<Int32>;
  private let m_weights: array<Int32>;
  private let m_active: array<Bool>;
  private let m_picks: array<Int32>;
  private let m_codes: array<Int32>;

  // result
  private let m_found: Bool;
  private let m_path: array<Int32>;
  private let m_weight: Int32;
  private let m_mask: Int32;
  private let m_optimal: Bool;
  private let m_nodes: Int32;

  // phases: 0 init, 1 gen, 2 sort, 3 search, 4 done
  private let m_phase: Int32;
  private let m_sliceLeft: Int32;

  // init
  private let m_p: Int32;
  private let m_room: Int32;
  private let m_baseWeight: Int32;
  private let m_baseMask: Int32;
  private let m_uniq: array<Int32>;
  private let m_parents: array<Int32>;

  // variants: symbols (flat), wildcard bit set, bound
  private let m_vSyms: array<Int32>;
  private let m_vOff: array<Int32>;
  private let m_vLen: array<Int32>;
  private let m_vWild: array<Int32>;
  private let m_vWeight: array<Int32>;

  // gen
  private let m_genMask: Int32;
  private let m_genM: Int32;
  private let m_permActive: Bool;
  private let m_perm: array<Int32>;
  private let m_permC: array<Int32>;
  private let m_permI: Int32;
  private let m_curBound: Int32;

  // search
  private let m_order: array<Int32>;
  private let m_clsStart: Int32;
  private let m_clsEnd: Int32;
  private let m_level: Int32;
  private let m_vi: Int32;
  private let m_dfsActive: Bool;
  private let m_bestFound: Bool;
  private let m_bestWeight: Int32;
  private let m_bestLen: Int32;
  private let m_bestPath: array<Int32>;
  private let m_bestMask: Int32;

  // dfs
  private let m_curV: Int32;
  private let m_curLen: Int32;
  private let m_d: Int32;
  private let m_used: array<Bool>;
  private let m_dfsPath: array<Int32>;
  private let m_it: array<Int32>;
  private let m_jj: array<Int32>;
  private let m_ww: array<Int32>;

  // ---- setup ----

  public func Setup(n: Int32, grid: array<Int32>, bufferSize: Int32, objective: BSObjective, maxNodes: Int32) {
    this.m_maxDaemons = 8;
    this.m_maxBuffer = 30;
    ArrayClear(this.m_pow2);
    let v: Int32 = 1;
    let i: Int32 = 0;
    while i <= 30 {
      ArrayPush(this.m_pow2, v);
      if i < 30 {
        v = v * 2;
      }
      i += 1;
    }
    this.m_n = n;
    this.m_grid = grid;
    this.m_buffer = Min(bufferSize, this.m_maxBuffer);
    this.m_objective = objective;
    this.m_maxNodes = maxNodes;
    ArrayClear(this.m_dSyms);
    ArrayClear(this.m_dOff);
    ArrayClear(this.m_dLen);
    ArrayClear(this.m_weights);
    ArrayClear(this.m_active);
    ArrayClear(this.m_picks);
    ArrayClear(this.m_codes);
    this.m_found = false;
    ArrayClear(this.m_path);
    this.m_weight = 0;
    this.m_mask = 0;
    this.m_optimal = true;
    this.m_nodes = 0;
    this.m_phase = 0;
    this.m_bestFound = false;
    this.m_bestWeight = 0;
    this.m_bestLen = 0;
    ArrayClear(this.m_bestPath);
    this.m_bestMask = 0;
  }

  // Daemons beyond index 29 are ignored (bit masks are Int32).
  public func AddDaemon(syms: array<Int32>, weight: Int32, active: Bool) {
    if ArraySize(this.m_dLen) >= 30 {
      return;
    }
    ArrayPush(this.m_dOff, ArraySize(this.m_dSyms));
    ArrayPush(this.m_dLen, ArraySize(syms));
    for s in syms {
      ArrayPush(this.m_dSyms, s);
    }
    ArrayPush(this.m_weights, weight);
    ArrayPush(this.m_active, active);
  }

  public func AddPick(cell: Int32) {
    ArrayPush(this.m_picks, cell);
    ArrayPush(this.m_codes, this.m_grid[cell]);
  }

  // ---- results ----

  public func IsDone() -> Bool {
    return this.m_phase == 4;
  }

  public func IsFound() -> Bool {
    return this.m_found;
  }

  public func GetPath() -> array<Int32> {
    return this.m_path;
  }

  public func GetWeight() -> Int32 {
    return this.m_weight;
  }

  public func GetMask() -> Int32 {
    return this.m_mask;
  }

  public func GetBaseMask() -> Int32 {
    return this.m_baseMask;
  }

  public func IsOptimal() -> Bool {
    return this.m_optimal;
  }

  public func GetNodes() -> Int32 {
    return this.m_nodes;
  }

  public func HasBit(mask: Int32, i: Int32) -> Bool {
    return (mask & this.m_pow2[i]) != 0;
  }

  // ---- driver ----

  // Runs up to `budget` nodes. Returns true when finished.
  public func Step(budget: Int32) -> Bool {
    this.m_sliceLeft = budget;
    while this.m_phase != 4 && this.m_sliceLeft > 0 {
      if this.m_nodes >= this.m_maxNodes {
        this.m_optimal = false;
        this.FinishBest();
        break;
      }
      switch this.m_phase {
        case 0:
          this.Init();
          break;
        case 1:
          this.GenStep();
          break;
        case 2:
          this.SortVariants();
          break;
        default:
          this.SearchStep();
      }
    }
    return this.m_phase == 4;
  }

  private func CountNode() {
    this.m_nodes += 1;
    this.m_sliceLeft -= 1;
  }

  private func Finish() {
    this.m_phase = 4;
  }

  // ---- game rules ----

  // Naive matcher: on a wrong symbol the progress resets; the symbol counts
  // as a new start if it equals the first symbol of the daemon.
  public func DaemonDone(codes: array<Int32>, d: Int32) -> Bool {
    let off: Int32 = this.m_dOff[d];
    let len: Int32 = this.m_dLen[d];
    let progress: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(codes) {
      let ch: Int32 = codes[i];
      if ch == this.m_dSyms[off + progress] {
        progress += 1;
        if progress == len {
          return true;
        }
      } else {
        if ch == this.m_dSyms[off] {
          progress = 1;
        } else {
          progress = 0;
        }
      }
      i += 1;
    }
    return false;
  }

  // Sets m_evalWeight / m_evalMask.
  private let m_evalWeight: Int32;
  private let m_evalMask: Int32;

  private func Eval(codes: array<Int32>) {
    this.m_evalWeight = 0;
    this.m_evalMask = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_dLen) {
      if this.m_active[i] && this.m_dLen[i] > 0 && this.DaemonDone(codes, i) {
        this.m_evalWeight += this.m_weights[i];
        this.m_evalMask = this.m_evalMask | this.m_pow2[i];
      }
      i += 1;
    }
  }

  // Is daemon `needle` a contiguous part of daemon `hay`?
  private func DaemonContains(hay: Int32, needle: Int32) -> Bool {
    let hOff: Int32 = this.m_dOff[hay];
    let hLen: Int32 = this.m_dLen[hay];
    let nOff: Int32 = this.m_dOff[needle];
    let nLen: Int32 = this.m_dLen[needle];
    let s: Int32 = 0;
    while s + nLen <= hLen {
      let j: Int32 = 0;
      while j < nLen && this.m_dSyms[hOff + s + j] == this.m_dSyms[nOff + j] {
        j += 1;
      }
      if j == nLen {
        return true;
      }
      s += 1;
    }
    return false;
  }

  private func DaemonEquals(a: Int32, b: Int32) -> Bool {
    if this.m_dLen[a] != this.m_dLen[b] {
      return false;
    }
    let j: Int32 = 0;
    while j < this.m_dLen[a] {
      if this.m_dSyms[this.m_dOff[a] + j] != this.m_dSyms[this.m_dOff[b] + j] {
        return false;
      }
      j += 1;
    }
    return true;
  }

  // ---- phase 0: init ----

  private func Init() {
    this.m_p = ArraySize(this.m_picks);
    this.m_room = this.m_buffer - this.m_p;
    this.Eval(this.m_codes);
    this.m_baseWeight = this.m_evalWeight;
    this.m_baseMask = this.m_evalMask;
    // remaining daemons, highest weight first (stable insertion sort)
    let order: array<Int32>;
    let i: Int32 = 0;
    while i < ArraySize(this.m_dLen) {
      if this.m_active[i] && this.m_dLen[i] > 0 && !this.HasBit(this.m_baseMask, i) {
        let pos: Int32 = ArraySize(order);
        ArrayPush(order, i);
        while pos > 0 && this.m_weights[order[pos - 1]] < this.m_weights[i] {
          order[pos] = order[pos - 1];
          pos -= 1;
        }
        order[pos] = i;
      }
      i += 1;
    }
    ArrayClear(this.m_uniq);
    for idx in order {
      let dup: Bool = false;
      for u in this.m_uniq {
        if this.DaemonEquals(u, idx) {
          dup = true;
        }
      }
      if !dup && ArraySize(this.m_uniq) < this.m_maxDaemons {
        ArrayPush(this.m_uniq, idx);
      }
    }
    let m: Int32 = ArraySize(this.m_uniq);
    ArrayClear(this.m_parents);
    let a: Int32 = 0;
    while a < m {
      let bits: Int32 = 0;
      let b: Int32 = 0;
      while b < m {
        if a != b && this.DaemonContains(this.m_uniq[b], this.m_uniq[a]) {
          bits = bits | this.m_pow2[b];
        }
        b += 1;
      }
      ArrayPush(this.m_parents, bits);
      a += 1;
    }
    ArrayClear(this.m_vSyms);
    ArrayClear(this.m_vOff);
    ArrayClear(this.m_vLen);
    ArrayClear(this.m_vWild);
    ArrayClear(this.m_vWeight);
    this.m_genMask = 0;
    this.m_genM = m;
    this.m_permActive = false;
    if this.m_room <= 0 || m == 0 {
      this.Finish();
      return;
    }
    this.m_phase = 1;
  }

  // ---- phase 1: subsets x Heap's permutations x overlaps ----

  private func GenStep() {
    if !this.m_permActive {
      this.m_genMask += 1;
      if this.m_genMask >= this.m_pow2[this.m_genM] {
        this.m_phase = 2;
        return;
      }
      ArrayClear(this.m_perm);
      let b: Int32 = 0;
      while b < this.m_genM {
        if this.HasBit(this.m_genMask, b) {
          ArrayPush(this.m_perm, b);
        }
        b += 1;
      }
      for a in this.m_perm {
        if (this.m_parents[a] & this.m_genMask) != 0 {
          return; // a child together with one of its parents: implied, skip
        }
      }
      this.m_curBound = this.IntendedWeight();
      ArrayClear(this.m_permC);
      ArrayResize(this.m_permC, ArraySize(this.m_perm));
      let z: Int32 = 0;
      while z < ArraySize(this.m_permC) {
        this.m_permC[z] = 0;
        z += 1;
      }
      this.m_permI = 1;
      this.m_permActive = true;
      this.EmitPermutation();
      return;
    }
    // Heap's algorithm, one permutation per call
    let length: Int32 = ArraySize(this.m_perm);
    while this.m_permI < length {
      let i: Int32 = this.m_permI;
      if this.m_permC[i] < i {
        let k: Int32 = 0;
        if i % 2 == 1 {
          k = this.m_permC[i];
        }
        let tmp: Int32 = this.m_perm[i];
        this.m_perm[i] = this.m_perm[k];
        this.m_perm[k] = tmp;
        this.m_permC[i] += 1;
        this.m_permI = 1;
        this.EmitPermutation();
        return;
      }
      this.m_permC[i] = 0;
      this.m_permI += 1;
    }
    this.m_permActive = false;
  }

  // Base weight plus every remaining daemon contained in a member. Upper bound
  // for any plan built from this subset (see DESIGN.md, Implementation notes).
  private func IntendedWeight() -> Int32 {
    let w: Int32 = this.m_baseWeight;
    let i: Int32 = 0;
    while i < ArraySize(this.m_dLen) {
      if this.m_active[i] && this.m_dLen[i] > 0 && !this.HasBit(this.m_baseMask, i) {
        let hit: Bool = false;
        for b in this.m_perm {
          if !hit && this.DaemonContains(this.m_uniq[b], i) {
            hit = true;
          }
        }
        if hit {
          w += this.m_weights[i];
        }
      }
      i += 1;
    }
    return w;
  }

  private func EmitPermutation() {
    this.CountNode();
    let first: Int32 = this.m_uniq[this.m_perm[0]];
    if this.m_dLen[first] > this.m_buffer {
      return;
    }
    let t: array<Int32>;
    let j: Int32 = 0;
    while j < this.m_dLen[first] {
      ArrayPush(t, this.m_dSyms[this.m_dOff[first] + j]);
      j += 1;
    }
    this.ExpandMerge(t, 1, 1);
  }

  // Depth-first over overlap choices, largest overlap first. Depth <= 8.
  private func ExpandMerge(t: array<Int32>, nxt: Int32, brk: Int32) {
    if nxt == ArraySize(this.m_perm) {
      this.EmitTarget(t, brk);
      return;
    }
    let d: Int32 = this.m_uniq[this.m_perm[nxt]];
    let dOff: Int32 = this.m_dOff[d];
    let dLen: Int32 = this.m_dLen[d];
    let tLen: Int32 = ArraySize(t);
    let o: Int32 = Min(tLen, dLen - 1);
    while o >= 0 {
      let ok: Bool = true;
      let j: Int32 = 0;
      while ok && j < o {
        if t[tLen - o + j] != this.m_dSyms[dOff + j] {
          ok = false;
        }
        j += 1;
      }
      if ok && tLen + dLen - o <= this.m_buffer {
        let merged: array<Int32> = t;
        j = o;
        while j < dLen {
          ArrayPush(merged, this.m_dSyms[dOff + j]);
          j += 1;
        }
        let nbrk: Int32 = brk;
        if o == 0 {
          nbrk = brk | this.m_pow2[tLen];
        }
        this.ExpandMerge(merged, nxt + 1, nbrk);
      }
      o -= 1;
    }
  }

  // Overlaps the target with the suffix of the codes entered so far.
  private func EmitTarget(t: array<Int32>, brk: Int32) {
    this.CountNode();
    let cLen: Int32 = ArraySize(this.m_codes);
    let tLen: Int32 = ArraySize(t);
    let o: Int32 = Min(cLen, tLen - 1);
    while o >= 0 {
      let ok: Bool = true;
      let j: Int32 = 0;
      while ok && j < o {
        if this.m_codes[cLen - o + j] != t[j] {
          ok = false;
        }
        j += 1;
      }
      if ok && tLen - o <= this.m_room {
        ArrayPush(this.m_vOff, ArraySize(this.m_vSyms));
        ArrayPush(this.m_vLen, tLen - o);
        j = o;
        while j < tLen {
          ArrayPush(this.m_vSyms, t[j]);
          j += 1;
        }
        ArrayPush(this.m_vWild, brk / this.m_pow2[o]);
        ArrayPush(this.m_vWeight, this.m_curBound);
      }
      o -= 1;
    }
  }

  // ---- phase 2: weight desc, length asc, generation order (stable) ----

  private func SortVariants() {
    this.CountNode();
    let count: Int32 = ArraySize(this.m_vLen);
    ArrayClear(this.m_order);
    if count == 0 {
      this.Finish();
      return;
    }
    let minW: Int32 = this.m_vWeight[0];
    let maxW: Int32 = this.m_vWeight[0];
    let v: Int32 = 0;
    while v < count {
      minW = Min(minW, this.m_vWeight[v]);
      maxW = Max(maxW, this.m_vWeight[v]);
      v += 1;
    }
    // stable counting sort on key = (maxW - weight) * 32 + length
    let keys: Int32 = (maxW - minW + 1) * 32;
    let start: array<Int32>;
    ArrayResize(start, keys + 1);
    let k: Int32 = 0;
    while k <= keys {
      start[k] = 0;
      k += 1;
    }
    v = 0;
    while v < count {
      start[(maxW - this.m_vWeight[v]) * 32 + this.m_vLen[v] + 1] += 1;
      v += 1;
    }
    k = 1;
    while k <= keys {
      start[k] += start[k - 1];
      k += 1;
    }
    ArrayResize(this.m_order, count);
    v = 0;
    while v < count {
      let key: Int32 = (maxW - this.m_vWeight[v]) * 32 + this.m_vLen[v];
      this.m_order[start[key]] = v;
      start[key] += 1;
      v += 1;
    }
    this.m_clsStart = 0;
    this.m_clsEnd = this.ClassEnd(0);
    if Equals(this.m_objective, BSObjective.Weighted) {
      this.m_level = this.m_vLen[this.m_order[0]];
    } else {
      this.m_level = 1;
    }
    this.m_vi = 0;
    this.m_dfsActive = false;
    this.m_phase = 3;
  }

  private func ClassEnd(start: Int32) -> Int32 {
    let w: Int32 = this.m_vWeight[this.m_order[start]];
    let e: Int32 = start;
    while e < ArraySize(this.m_order) && this.m_vWeight[this.m_order[e]] == w {
      e += 1;
    }
    return e;
  }

  // ---- phase 3: search ----

  private func SearchStep() {
    if this.m_dfsActive {
      this.DfsRun();
      return;
    }
    if Equals(this.m_objective, BSObjective.Weighted) {
      this.NextWeighted();
    } else {
      this.NextFastest();
    }
  }

  // Branch and bound over classes of equal bound, shortest plans first.
  private func NextWeighted() {
    if this.m_clsStart >= ArraySize(this.m_order) {
      this.FinishBest();
      return;
    }
    let bound: Int32 = this.m_vWeight[this.m_order[this.m_clsStart]];
    if this.m_bestFound && bound < this.m_bestWeight {
      this.FinishBest();
      return;
    }
    if this.m_level > this.m_room
      || (this.m_bestFound && bound == this.m_bestWeight && this.m_level >= this.m_bestLen) {
      this.m_clsStart = this.m_clsEnd;
      if this.m_clsStart < ArraySize(this.m_order) {
        this.m_clsEnd = this.ClassEnd(this.m_clsStart);
        this.m_level = this.m_vLen[this.m_order[this.m_clsStart]];
      }
      this.m_vi = 0;
      return;
    }
    let idx: Int32 = this.m_clsStart + this.m_vi;
    if idx >= this.m_clsEnd || this.m_vLen[this.m_order[idx]] > this.m_level {
      this.m_vi = 0;
      this.m_level += 1;
      return;
    }
    this.m_vi += 1;
    this.DfsBegin(this.m_order[idx], this.m_level);
  }

  // Shortest plan first; within one length, the highest weight.
  private func NextFastest() {
    if this.m_level > this.m_room {
      this.FinishBest();
      return;
    }
    if this.m_vi >= ArraySize(this.m_order) {
      if this.m_bestFound {
        this.FinishBest();
        return;
      }
      this.m_vi = 0;
      this.m_level += 1;
      return;
    }
    let v: Int32 = this.m_order[this.m_vi];
    if this.m_bestFound && this.m_vWeight[v] <= this.m_bestWeight {
      this.FinishBest();
      return;
    }
    this.m_vi += 1;
    if this.m_vLen[v] <= this.m_level {
      this.DfsBegin(v, this.m_level);
    }
  }

  private func FinishBest() {
    if this.m_bestFound {
      this.m_found = true;
      this.m_path = this.m_bestPath;
      this.m_weight = this.m_bestWeight;
      this.m_mask = this.m_bestMask;
    }
    this.Finish();
  }

  // ---- the DFS (explicit stack) ----

  private func DfsBegin(v: Int32, length: Int32) {
    this.m_curV = v;
    this.m_curLen = length;
    this.m_d = 0;
    let cells: Int32 = this.m_n * this.m_n;
    ArrayResize(this.m_used, cells);
    let c: Int32 = 0;
    while c < cells {
      this.m_used[c] = false;
      c += 1;
    }
    for pick in this.m_picks {
      this.m_used[pick] = true;
    }
    ArrayResize(this.m_dfsPath, length);
    ArrayResize(this.m_it, length + 1);
    ArrayResize(this.m_jj, length + 1);
    ArrayResize(this.m_ww, length + 1);
    this.m_it[0] = 0;
    this.m_jj[0] = 0;
    this.m_ww[0] = length - this.m_vLen[v];
    this.m_dfsActive = true;
  }

  private func LineCell(d: Int32, idx: Int32) -> Int32 {
    let k: Int32 = this.m_p + d;
    if k == 0 {
      return idx;
    }
    let prev: Int32;
    if d > 0 {
      prev = this.m_dfsPath[d - 1];
    } else {
      prev = this.m_picks[this.m_p - 1];
    }
    if k % 2 == 1 {
      return idx * this.m_n + prev % this.m_n;
    }
    return (prev / this.m_n) * this.m_n + idx;
  }

  private func DfsRun() {
    let off: Int32 = this.m_vOff[this.m_curV];
    let len: Int32 = this.m_vLen[this.m_curV];
    let wild: Int32 = this.m_vWild[this.m_curV];
    let n2: Int32 = 2 * this.m_n;
    while this.m_sliceLeft > 0 {
      let d: Int32 = this.m_d;
      if this.m_it[d] >= n2 {
        if d == 0 {
          this.m_dfsActive = false; // exhausted
          return;
        }
        this.m_d = d - 1;
        this.m_used[this.m_dfsPath[d - 1]] = false;
      } else {
        let idx: Int32 = this.m_it[d];
        this.m_it[d] = idx + 1;
        let cell: Int32 = this.LineCell(d, idx / 2);
        if !this.m_used[cell] {
          let j: Int32 = this.m_jj[d];
          let w: Int32 = this.m_ww[d];
          let take: Bool = false;
          let nj: Int32 = j;
          let nw: Int32 = w;
          if idx % 2 == 0 {
            if j < len && this.m_grid[cell] == this.m_vSyms[off + j] {
              take = true;
              nj = j + 1;
            }
          } else {
            if w > 0 && this.HasBit(wild, j) {
              take = true;
              nw = w - 1;
            }
          }
          if take {
            this.CountNode();
            this.m_dfsPath[d] = cell;
            if d + 1 == this.m_curLen {
              if this.Leaf() {
                return;
              }
            } else {
              this.m_used[cell] = true;
              this.m_d = d + 1;
              this.m_it[d + 1] = 0;
              this.m_jj[d + 1] = nj;
              this.m_ww[d + 1] = nw;
            }
          }
        }
      }
    }
  }

  // Scores a complete plan. Returns true to stop this DFS early.
  private func Leaf() -> Bool {
    let codes: array<Int32> = this.m_codes;
    for c in this.m_dfsPath {
      ArrayPush(codes, this.m_grid[c]);
    }
    this.Eval(codes);
    let weight: Int32 = this.m_evalWeight;
    if weight > this.m_baseWeight {
      if !this.m_bestFound || weight > this.m_bestWeight
        || (weight == this.m_bestWeight && this.m_curLen < this.m_bestLen) {
        this.m_bestFound = true;
        this.m_bestWeight = weight;
        this.m_bestLen = this.m_curLen;
        this.m_bestPath = this.m_dfsPath;
        this.m_bestMask = this.m_evalMask;
      }
    }
    if weight >= this.m_vWeight[this.m_curV] {
      this.m_dfsActive = false; // the bound is reached: nothing better here
      return true;
    }
    return false; // e.g. the naive matcher rejects this layout: keep searching
  }
}
