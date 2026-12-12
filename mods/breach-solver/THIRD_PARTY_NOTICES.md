<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Third-party notices

breach-solver is licensed under AGPL-3.0-or-later. Some of its files contain material derived from the project
below, which is licensed under the MIT License. Those files carry the SPDX expression
`AGPL-3.0-or-later AND MIT` and keep the original copyright line.

## Breach Protocol Autosolver

- Source: github.com/marcincichocki/breach-protocol-autosolver (version 2.12.0, `src/core/solver/` and
  `src/core/bp-registry/`)
- Used in:
  - `r6/scripts/BreachSolver/Solver.reds` and `tests/solver_ref.py`: the solver core (overlap merge, Heap's
    permutations, child daemons, subset ranking, the tail and breaks path search), ported and extended.
  - `tests/test_solver.py`: test cases ported from the project's `*.spec.ts` files.
  - `tests/fixtures/autosolver-boards.json` and `tests/fixtures/autosolver-sequences.json`: the project's test boards
    (`test-data.json`, `registry.json`) and sequence expectations (`sequences.json`), converted to JSON.

```text
MIT License

Copyright (c) 2021 Marcin Cichocki

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## RED4ext.SDK

- Source: github.com/WopsS/RED4ext.SDK (commit 73092eaace95f65a5859eaadef1da5bc4682f23e), downloaded at build time by
  `native/CMakeLists.txt`; not stored in this repository.
- Used in: `native/` (header-only). Its code is compiled into `BreachSolverNative.dll`, so this notice ships with the
  DLL.

```text
MIT License

Copyright (c) 2020 - present Octavian Dima

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## Not included

- Daemon - Skip Breach Protocol (github.com/m1nsook/CP2077, MIT): only its approach to reading the board is followed
  (see README credits). No code from it is included, so its notice is not required. The grid widget path used as the
  first lookup in `Overlay.reds` was documented by that project for game 2.5.
- M1 Arc (GPL-3.0), Daemon's native parts and Hack Helper (no license): nothing is used. Their code was not read for
  the native plugin (clean-room; see DESIGN.md, implementation notes v0.2.0).
