#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
"""Player texts of a mod: check the language files, build the ArchiveXL sources, write and read translator tables.

A translatable mod keeps one file per language in mods/<mod>/localization/<language>.json: a flat JSON object
{"<key>": "<text>"}. en-us.json is the reference (it defines the keys and their order); every other file may leave
texts out, the game then shows the English one. A new language needs nothing but its file.

    python scripts/mod_texts.py check  loot-and-crafting
    python scripts/mod_texts.py export loot-and-crafting [--lang de-de] table.csv
    python scripts/mod_texts.py import loot-and-crafting --lang de-de table.csv
    python scripts/mod_texts.py build  loot-and-crafting --name LootAndCrafting --out <folder>     (used by assets/build.ps1)
    python scripts/mod_texts.py verify loot-and-crafting <folder with the built files as WolvenKit JSON>

check exits with 1 on an error (unknown key, broken placeholder, too long, control characters); missing texts and
texts that may be too wide are only listed.
"""
import argparse
import csv
import io
import json
import os
import re
import sys
import unicodedata

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFERENCE = "en-us"
# The game's text languages (the codes ArchiveXL accepts).
LANGUAGES = {
    "ar-ar": "Arabic", "cz-cz": "Czech", "de-de": "German", "en-us": "English", "es-es": "Spanish",
    "es-mx": "Spanish (Latin America)", "fr-fr": "French", "hu-hu": "Hungarian", "it-it": "Italian",
    "jp-jp": "Japanese", "kr-kr": "Korean", "pl-pl": "Polish", "pt-br": "Portuguese (Brazil)", "ru-ru": "Russian",
    "th-th": "Thai", "tr-tr": "Turkish", "ua-ua": "Ukrainian", "zh-cn": "Simplified Chinese",
    "zh-tw": "Traditional Chinese",
}
MAX_DESCRIPTION = 200  # characters; the info text on the settings page is cut after about two lines
MAX_LABEL = 36  # characters; a label wraps from about 40
# Chinese, Japanese and Korean letters are about twice as wide as Latin ones: only a hint, never an error.
WIDE_DESCRIPTION = 235
WIDE_LABEL = 40
# Simplified Chinese labels: 32 fits on one line, 38 wrapped into the next row (seen in the game, 2.50). An error.
# The font draws quotation marks like “ ” as wide as a letter, so they count 2 here.
MAX_LABEL_WIDTH = {"zh-cn": 32}
# Characters the game's own font of a language does not have (checked in the font's character table, game 2.50).
NO_GLYPH = {"zh-cn": {"\u300c": "\u201c", "\u300d": "\u201d", "\u00d7": "x", "\u2212": "-"}}
PLACEHOLDER = re.compile(r"\{\w+\}")
KEY = re.compile(r"^[A-Za-z][\w-]*$")
# ArchiveXL stores an entry under the 32-bit hash of its key too. The game's own text ids are small numbers; a key that
# hashes into that range would replace a game text.
GAME_IDS_BELOW = 1_000_000


class TextError(Exception):
    pass


def text_dir(mod):
    return os.path.join(REPO, "mods", mod, "localization")


def _no_duplicates(pairs):
    out = {}
    for k, v in pairs:
        if k in out:
            raise TextError(f"key {k} appears twice")
        out[k] = v
    return out


def read_language(path):
    with open(path, encoding="utf-8") as f:
        try:
            data = json.load(f, object_pairs_hook=_no_duplicates)
        except ValueError as e:
            raise TextError(f"{os.path.basename(path)}: not valid JSON ({e})") from e
        except TextError as e:
            raise TextError(f"{os.path.basename(path)}: {e}") from e
    if not isinstance(data, dict) or not all(isinstance(v, str) for v in data.values()):
        raise TextError(f"{os.path.basename(path)}: must be one object of key: text")
    return data


def load(folder):
    """{language: {key: text}}, en-us first."""
    out = {}
    names = sorted(n for n in os.listdir(folder) if n.endswith(".json"))
    for name in sorted(names, key=lambda n: n != REFERENCE + ".json"):
        out[name[:-len(".json")]] = read_language(os.path.join(folder, name))
    if REFERENCE not in out:
        raise TextError(f"no {REFERENCE}.json in {folder}")
    return out


def dump(texts, reference):
    """File content: the reference's order, one text per line, readable letters."""
    ordered = {k: texts[k] for k in reference if k in texts}
    return json.dumps(ordered, ensure_ascii=False, indent=2) + "\n"


def width(text, double="WF"):
    return sum(2 if unicodedata.east_asian_width(c) in double else 1 for c in text)


def fnv1a32(text):
    h = 0x811C9DC5
    for b in text.encode("utf-8"):
        h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF
    return h


def limit_of(key):
    if key.endswith("-Desc"):
        return MAX_DESCRIPTION
    if key.endswith("-Name"):
        return MAX_LABEL
    return None


def check_text(key, text, english, lang=REFERENCE):
    """Errors of one text."""
    errors = []
    if not text.strip():
        return ["is empty (leave the key out instead)"]
    if sorted(PLACEHOLDER.findall(text)) != sorted(PLACEHOLDER.findall(english)) or \
            PLACEHOLDER.sub("", text).count("{") or PLACEHOLDER.sub("", text).count("}"):
        errors.append(f"placeholders differ, needed: {', '.join(PLACEHOLDER.findall(english)) or 'none'}")
    if limit_of(key) and len(text) > limit_of(key):
        errors.append(f"has {len(text)} characters, at most {limit_of(key)}")
    widest = MAX_LABEL_WIDTH.get(lang) if key.endswith("-Name") else None
    if widest and width(text, "WFA") > widest:
        errors.append(f"is {width(text, 'WFA')} wide, at most {widest} (a Chinese letter or quotation mark counts 2)")
    # control, invisible and direction-changing characters, private use; markup the game would interpret
    if any(unicodedata.category(c) in ("Cc", "Cf", "Co", "Cn", "Zl", "Zp") for c in text):
        errors.append("has a control or invisible character")
    errors += [f"has {c}, which the game's font lacks (use {good})" for c, good in NO_GLYPH.get(lang, {}).items()
               if c in text]
    if "<" in text or ">" in text:
        errors.append("has < or >, which the game reads as formatting")
    if text != text.strip() and english == english.strip():
        errors.append("starts or ends with a space")
    return errors


def check(texts):
    """(errors, warnings, {language: [missing keys]}) of all language files."""
    english = texts[REFERENCE]
    errors, warnings, missing = [], [], {}
    hashes = {}
    for key in english:
        if not KEY.match(key):
            errors.append(f"{REFERENCE}: {key}: use letters, digits, - and _ only")
        h = fnv1a32(key)
        if h < GAME_IDS_BELOW or h in hashes:
            errors.append(f"{REFERENCE}: {key}: its hash collides, choose another key")
        hashes[h] = key
    for lang, own in texts.items():
        if lang not in LANGUAGES:
            errors.append(f"{lang}: not a language of the game ({', '.join(sorted(LANGUAGES))})")
        for key, text in own.items():
            if key not in english:
                errors.append(f"{lang}: {key}: unknown key")
                continue
            errors += [f"{lang}: {key}: {e}" for e in check_text(key, text, english[key], lang)]
            wide = {MAX_DESCRIPTION: WIDE_DESCRIPTION, MAX_LABEL: WIDE_LABEL}.get(limit_of(key))
            if wide and width(text) > wide:
                warnings.append(f"{lang}: {key}: may be too wide ({width(text)} of about {wide} Latin letters)")
        if lang != REFERENCE:
            missing[lang] = [k for k in english if k not in own]
    return errors, warnings, missing


def resource_dir(mod):
    return "mod\\" + mod.replace("-", "_") + "\\localization"


def complete(texts, lang):
    """The texts a language's archive file holds: its own, English where one is missing."""
    return {k: texts[lang].get(k, v) for k, v in texts[REFERENCE].items()}


def wolvenkit_json(entries):
    """An onscreens resource (JsonResource) as WolvenKit JSON; ArchiveXL makes the numeric key from secondaryKey."""
    return {
        "Header": {"WolvenKitVersion": "9.1.1", "WKitJsonVersion": "0.0.9", "GameVersion": 2310, "DataType": "CR2W"},
        "Data": {
            "Version": 195, "BuildVersion": 0,
            "RootChunk": {
                "$type": "JsonResource", "cookingPlatform": "PLATFORM_PC",
                "root": {"HandleId": "0", "Data": {
                    "$type": "localizationPersistenceOnScreenEntries",
                    "entries": [{"$type": "localizationPersistenceOnScreenEntry", "femaleVariant": text,
                                 "maleVariant": "", "primaryKey": "0", "secondaryKey": key}
                                for key, text in entries.items()]}}},
            "EmbeddedFiles": []}}


def extension_yaml(mod, langs):
    """The .archive.xl: en-us first, because ArchiveXL uses the first language for all languages without a file."""
    lines = ["# SPDX-License-Identifier: AGPL-3.0-or-later",
             "# Copyright (C) 2026 Johannes Skalla",
             f"# Built from mods/{mod}/localization by scripts/mod_texts.py. The first language is the fallback.",
             "localization:", "  onscreens:"]
    lines += [f"    {lang}: {resource_dir(mod)}\\{lang}.json" for lang in langs]
    return "\n".join(lines) + "\n"


def build(mod, texts, name, out):
    folder = os.path.join(out, "json", *resource_dir(mod).split("\\"))
    os.makedirs(folder, exist_ok=True)
    for lang in texts:
        with open(os.path.join(folder, lang + ".json.json"), "w", encoding="utf-8") as f:
            json.dump(wolvenkit_json(complete(texts, lang)), f, ensure_ascii=False)
    with open(os.path.join(out, name + ".archive.xl"), "w", encoding="utf-8", newline="\n") as f:
        f.write(extension_yaml(mod, list(texts)))


def verify(texts, folder):
    """Differences between the texts and the built files (serialized back by WolvenKit)."""
    bad = []
    for lang in texts:
        with open(os.path.join(folder, lang + ".json.json"), encoding="utf-8") as f:
            entries = json.load(f)["Data"]["RootChunk"]["root"]["Data"]["entries"]
        got = {e["secondaryKey"]: e["femaleVariant"] for e in entries}
        if got != complete(texts, lang) or len(entries) != len(got) or any(e["primaryKey"] != "0" for e in entries):
            bad.append(lang)
    return bad


def _note(key, english):
    notes = []
    marks = PLACEHOLDER.findall(english)
    if marks:
        notes.append("keep " + " ".join(marks) + " (the game fills them in; their place in the sentence is free)")
    if key.endswith("-ReachLevel"):
        notes.append("without a translation the game's own 'Level requirement' text is used")
    if english != english.strip():
        notes.append("the space at the start or end belongs to the text")
    return "; ".join(notes)


def export_csv(texts, langs):
    out = io.StringIO()
    w = csv.writer(out, lineterminator="\r\n")
    w.writerow(["key", REFERENCE, *langs, "max characters", "note"])
    for key, english in texts[REFERENCE].items():
        w.writerow([key, english, *(texts.get(lang, {}).get(key, "") for lang in langs), limit_of(key) or "",
                    _note(key, english)])
    return out.getvalue()


def import_csv(content, texts, lang):
    """(texts of the language, problems) from a filled-in table. Empty cells keep the text the language file has;
    a row with an unknown key or an error is left out and listed."""
    english = texts[REFERENCE]
    head = content.splitlines()[0] if content else ""
    delimiter = max(",;\t", key=head.count)  # Excel writes the separator of its region
    rows = list(csv.DictReader(io.StringIO(content), delimiter=delimiter))
    if not rows or "key" not in rows[0] or lang not in rows[0]:
        raise TextError(f"the table needs the columns key and {lang}")
    new, problems = dict(texts.get(lang, {})), []
    for row in rows:
        key, text = (row["key"] or "").strip(), row[lang] or ""
        if not key and not text:
            continue
        if key not in english:
            problems.append(f"{key}: unknown key, left out")
            continue
        if not text.strip():
            continue
        if english[key] == english[key].strip():
            text = text.strip()
        if row.get(REFERENCE) is not None and row[REFERENCE].strip() != english[key].strip():
            problems.append(f"{key}: the English text has changed since the table was written, check the translation")
        errors = check_text(key, text, english[key], lang)
        if errors:
            problems += [f"{key}: {e}, left out" for e in errors]
            continue
        new[key] = text
    return new, problems


def report(texts):
    errors, warnings, missing = check(texts)
    for lang, own in texts.items():
        print(f"{lang} ({LANGUAGES.get(lang, '?')}): {len(own)} texts, {len(missing.get(lang, []))} missing")
        for key in missing.get(lang, []):
            print(f"  missing: {key}")
    for w in warnings:
        print("note:  " + w)
    for e in errors:
        print("ERROR: " + e)
    return 1 if errors else 0


def main(argv=None):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    for cmd in ("check", "export", "import", "build", "verify"):
        s = sub.add_parser(cmd)
        s.add_argument("mod")
        if cmd in ("export", "import"):
            s.add_argument("--lang", required=cmd == "import", choices=sorted(set(LANGUAGES) - {REFERENCE}))
            s.add_argument("csv")
        if cmd == "build":
            s.add_argument("--name", required=True, help="base name of the archive")
            s.add_argument("--out", required=True)
        if cmd == "verify":
            s.add_argument("folder")
    a = p.parse_args(argv)
    try:
        texts = load(text_dir(a.mod))
        if a.cmd == "check":
            return report(texts)
        if a.cmd == "export":
            langs = [a.lang] if a.lang else [lang for lang in texts if lang != REFERENCE]
            with open(a.csv, "w", encoding="utf-8-sig", newline="") as f:  # the mark makes Excel read UTF-8
                f.write(export_csv(texts, langs))
            print(f"wrote {a.csv}: {len(texts[REFERENCE])} texts, {', '.join(langs) or 'no'} language columns")
        elif a.cmd == "import":
            with open(a.csv, encoding="utf-8-sig", newline="") as f:
                new, problems = import_csv(f.read(), texts, a.lang)
            for m in problems:
                print("note:  " + m)
            texts[a.lang] = new
            with open(os.path.join(text_dir(a.mod), a.lang + ".json"), "w", encoding="utf-8", newline="\n") as f:
                f.write(dump(new, texts[REFERENCE]))
            return report(texts)
        elif a.cmd == "build":
            if report(texts):
                return 1
            build(a.mod, texts, a.name, a.out)
        elif a.cmd == "verify":
            bad = verify(texts, a.folder)
            if bad:
                print("ERROR: built file differs from the texts: " + ", ".join(bad))
                return 1
        return 0
    except (TextError, OSError) as e:
        print(f"ERROR: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
