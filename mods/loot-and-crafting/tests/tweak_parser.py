# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Tolerant reader for CDPR's REDmod TweakDB sources (``tools/redmod/tweaks/**/*.tweak``).

Only what the mod's checks need: records with their base, flats as Python values,
inline records as dicts, inheritance resolved on demand. ``name = value`` replaces
an inherited flat, ``+=`` appends to an inherited array, ``-=`` removes from it.
Not a full implementation of the format (no schema types, no defaults from
``package RTDB``).
"""

from __future__ import annotations

import os
import re

_TOKEN = re.compile(
    r"""
    (?P<ws>\s+)
  | (?P<comment>//[^\n]*|/\*.*?\*/)
  | (?P<string>"(?:[^"\\]|\\.)*")
  | (?P<number>-?\d+(?:\.\d*)?(?:[eE][-+]?\d+)?f?|-?\.\d+f?)
  | (?P<op>\+=|-=|[{}\[\]:;,=<>])
  | (?P<ident>[A-Za-z_$][A-Za-z0-9_.$]*)
    """,
    re.S | re.X,
)

TYPE_WORDS = {
    "string", "CName", "int", "float", "bool", "fk", "TweakDBID", "raRef", "ResRef",
    "Vector2", "Vector3", "Quaternion", "EulerAngles", "LocKey", "Color",
}


def tokenize(text: str):
    pos = 0
    out = []
    n = len(text)
    while pos < n:
        m = _TOKEN.match(text, pos)
        if not m:
            # Unknown character: skip it (tolerant).
            pos += 1
            continue
        pos = m.end()
        kind = m.lastgroup
        if kind in ("ws", "comment"):
            continue
        val = m.group(kind)
        out.append((kind, val))
    return out


class Inline(dict):
    """An inline record: ``{ ... } : Type``. ``base`` is the type or base record name."""

    def __init__(self, fields, base):
        super().__init__(fields)
        self.base = base


class Parser:
    def __init__(self, tokens):
        self.t = tokens
        self.i = 0

    def peek(self, k=0):
        j = self.i + k
        return self.t[j] if j < len(self.t) else (None, None)

    def next(self):
        tok = self.peek()
        self.i += 1
        return tok

    def accept(self, val):
        if self.peek()[1] == val:
            self.i += 1
            return True
        return False

    def parse_file(self):
        package = ""
        records = []
        while self.i < len(self.t):
            kind, val = self.peek()
            if val == "package":
                self.next()
                package = self.next()[1]
                continue
            if val == "using":
                self.next()
                while True:
                    self.next()
                    if not self.accept(","):
                        break
                continue
            if val == "[":
                # Record attributes such as [ notQueryable ].
                depth = 0
                while self.i < len(self.t):
                    v = self.next()[1]
                    if v == "[":
                        depth += 1
                    elif v == "]":
                        depth -= 1
                        if depth == 0:
                            break
                continue
            if kind == "ident":
                name = self.next()[1]
                base = None
                if self.accept(":"):
                    base = self.next()[1]
                    while self.accept(","):
                        self.next()
                if self.peek()[1] == "{":
                    fields = self.parse_block()
                    records.append((name, base, fields))
                    continue
                if self.peek()[1] in ("=", "+=", "-="):
                    # A top-level flat outside a record: skip its value.
                    self.next()
                    self.parse_value()
                    self.accept(";")
                    continue
                continue
            self.next()
        return package, records

    def parse_block(self):
        assert self.next()[1] == "{"
        fields = []
        while self.i < len(self.t):
            kind, val = self.peek()
            if val == "}":
                self.next()
                break
            if val == ";" or val == ",":
                self.next()
                continue
            # Optional type prefix: `string name`, `fk< Stat >[] name`, `CName name`.
            if kind == "ident" and val in TYPE_WORDS:
                self.next()
                if self.accept("<"):
                    while self.i < len(self.t) and not self.accept(">"):
                        self.next()
                while self.peek()[1] == "[" and self.peek(1)[1] == "]":
                    self.next()
                    self.next()
                kind, val = self.peek()
            if kind != "ident":
                self.next()
                continue
            name = self.next()[1]
            op = self.next()[1]
            if op not in ("=", "+=", "-="):
                continue
            value = self.parse_value()
            self.accept(";")
            fields.append((name, op, value))
        return fields

    def parse_value(self):
        kind, val = self.peek()
        if val == "[":
            self.next()
            items = []
            while self.i < len(self.t):
                if self.accept("]"):
                    break
                if self.accept(","):
                    continue
                items.append(self.parse_value())
            return items
        if val == "{":
            fields = self.parse_block()
            base = None
            if self.accept(":"):
                base = self.next()[1]
            return Inline(_fold(fields), base)
        self.next()
        if kind == "string":
            # Paths use backslashes; keep the text as written, only unescape quotes.
            return val[1:-1].replace('\\"', '"')
        if kind == "number":
            s = val[:-1] if val.endswith("f") else val
            try:
                return float(s) if ("." in s or "e" in s.lower()) else int(s)
            except ValueError:
                return s
        if val in ("true", "false"):
            return val == "true"
        return val


def _fold(fields):
    """Fold the (name, op, value) list of an inline block into a dict (no inheritance)."""
    out = {}
    for name, op, value in fields:
        if op == "=":
            out[name] = value
        elif op == "+=":
            out[name] = list(out.get(name, [])) + (value if isinstance(value, list) else [value])
        elif op == "-=":
            rem = value if isinstance(value, list) else [value]
            out[name] = [v for v in out.get(name, []) if v not in rem]
    return out


class TweakDB:
    """All records of a REDmod tweak tree, addressed by full name ``Package.Record``."""

    def __init__(self):
        self.raw = {}  # full name -> (base full name or None, [(field, op, value)], file)
        self._resolved = {}

    @classmethod
    def load(cls, root: str):
        db = cls()
        for dirpath, _dirs, files in os.walk(root):
            for fn in files:
                if fn.endswith(".tweak"):
                    db.add_file(os.path.join(dirpath, fn))
        return db

    def add_file(self, path):
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read()
        package, records = Parser(tokenize(text)).parse_file()
        if package == "RTDB":
            return  # type schemas, not records
        for name, base, fields in records:
            full = name if "." in name else (f"{package}.{name}" if package else name)
            self.raw[full] = (self._qualify(base, package), fields, path)

    def _qualify(self, base, package):
        if not base:
            return None
        if "." in base:
            return base
        cand = f"{package}.{base}" if package else base
        return cand

    def exists(self, name):
        return name in self.raw

    def base_of(self, name):
        entry = self.raw.get(name)
        if not entry:
            return None
        base = entry[0]
        if base and base not in self.raw:
            return None  # a schema type, not a record
        return base

    def resolve(self, name, _depth=0):
        """Flats of a record with inheritance applied (dict field -> value)."""
        if name in self._resolved:
            return self._resolved[name]
        entry = self.raw.get(name)
        if entry is None or _depth > 64:
            return {}
        base = self.base_of(name)
        out = dict(self.resolve(base, _depth + 1)) if base else {}
        for field, op, value in entry[1]:
            if op == "=":
                out[field] = value
            elif op == "+=":
                cur = out.get(field, [])
                out[field] = list(cur) + (value if isinstance(value, list) else [value])
            elif op == "-=":
                rem = value if isinstance(value, list) else [value]
                out[field] = [v for v in out.get(field, []) if v not in rem]
        self._resolved[name] = out
        return out

    def has_flat(self, name, field):
        return field in self.resolve(name)
