<!-- SPDX-License-Identifier: AGPL-3.0-or-later -->

# Third-party notices

CPModCore is licensed under AGPL-3.0-or-later. The plugin DLL is built with the project below, which is licensed under
the MIT License.

## RED4ext.SDK

- Source: github.com/WopsS/RED4ext.SDK (commit 73092eaace95f65a5859eaadef1da5bc4682f23e), downloaded at build time by
  `native/CMakeLists.txt`; not stored in this repository.
- Used in: `native/` (header-only). Its code is compiled into `CPModCore.dll`, so this notice ships with the DLL.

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

- M1 Arc (GPL-3.0) and Daemon - Skip Breach Protocol's native parts: nothing is used; their code was not read
  (clean-room; see DESIGN.md, "CPBreach").
- jackhumbert's RED4ext.SDK fork (MIT): only its documented approach to static natives was followed (see DESIGN.md,
  "Implementation notes (v0.2.3)"); no code from it is included.
- TagMarkerAtlasFix (MIT): only its description of the tag marker atlas was followed; no code from it is included.
