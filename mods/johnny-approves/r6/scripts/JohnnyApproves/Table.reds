// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Data model of the marked choices. The rows are in Choices.reds.

module JohnnyApproves

// One option of a choice node in a scene file.
public class JNAOption {
  // scnlocLocstringId of the option's text: the same in every language.
  public let id: Uint64;
  // 1 = raises the relationship value, -1 = gives up a raise, 0 = neither.
  public let relation: Int32;
  // 1 = the secret ending needs it, -1 = blocks it, 0 = neither.
  public let ending: Int32;
  // Filled at runtime from the game's own localization files (female and male
  // variant, interface and subtitle language). Never shipped with the mod.
  public let texts: array<String>;

  public func Marked() -> Bool {
    return this.relation != 0 || this.ending != 0;
  }

  public func AddText(text: String) {
    if StrLen(text) > 0 && !ArrayContains(this.texts, text) {
      ArrayPush(this.texts, text);
    }
  }

  public func HasText(text: String) -> Bool {
    return ArrayContains(this.texts, text);
  }

  // Same, ignoring a leading "[Action]" tag on either side.
  public func HasPlainText(text: String) -> Bool {
    let plain: String = JNAPlain(text);
    let i: Int32 = 0;
    if StrLen(plain) == 0 {
      return false;
    }
    while i < ArraySize(this.texts) {
      if Equals(JNAPlain(this.texts[i]), plain) {
        return true;
      }
      i += 1;
    }
    return false;
  }
}

// A choice node (scnChoiceNode) with all its options, also the unmarked ones:
// they tell this node apart from another one with the same short answer.
public class JNANode {
  public let file: Int32;
  public let scene: String;
  public let node: Int32;
  // Marked only while this fact is above 0 (None = always).
  public let fact: CName;
  public let options: array<ref<JNAOption>>;

  public func Opt(id: Uint64, relation: Int32, ending: Int32) -> ref<JNANode> {
    let o: ref<JNAOption> = new JNAOption();
    o.id = id;
    o.relation = relation;
    o.ending = ending;
    ArrayPush(this.options, o);
    return this;
  }

  // Index of the option with this text, or -1. Exact matches win.
  public func Find(text: String) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.options) {
      if this.options[i].HasText(text) {
        return i;
      }
      i += 1;
    }
    i = 0;
    while i < ArraySize(this.options) {
      if this.options[i].HasPlainText(text) {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  public func Name() -> String {
    return this.scene + "#" + IntToString(this.node);
  }
}

// A scene whose option texts are needed, and where the game keeps them.
public class JNAFile {
  public let scene: String;
  // Depot paths, "*" stands for the language folder (en-us, de-de, ...).
  public let paths: array<String>;
}

public class JNATable {
  public let files: array<ref<JNAFile>>;
  public let nodes: array<ref<JNANode>>;

  public static func Create() -> ref<JNATable> {
    let t: ref<JNATable> = new JNATable();
    JNAFillTable(t);
    return t;
  }

  public func File(scene: String, path: String, opt path2: String) {
    let f: ref<JNAFile> = new JNAFile();
    f.scene = scene;
    ArrayPush(f.paths, path);
    if StrLen(path2) > 0 {
      ArrayPush(f.paths, path2);
    }
    ArrayPush(this.files, f);
  }

  // A node of the file added last.
  public func Node(node: Int32, opt fact: CName) -> ref<JNANode> {
    let n: ref<JNANode> = new JNANode();
    n.file = ArraySize(this.files) - 1;
    n.scene = this.files[n.file].scene;
    n.node = node;
    n.fact = fact;
    ArrayPush(this.nodes, n);
    return n;
  }

  public func ClearTexts() {
    let i: Int32 = 0;
    let k: Int32;
    while i < ArraySize(this.nodes) {
      k = 0;
      while k < ArraySize(this.nodes[i].options) {
        ArrayClear(this.nodes[i].options[k].texts);
        k += 1;
      }
      i += 1;
    }
  }

  // Stores one localization entry with every option that uses its id.
  public func SetText(file: Int32, id: Uint64, female: String, male: String) {
    let i: Int32 = 0;
    let k: Int32;
    while i < ArraySize(this.nodes) {
      if this.nodes[i].file == file {
        k = 0;
        while k < ArraySize(this.nodes[i].options) {
          if this.nodes[i].options[k].id == id {
            this.nodes[i].options[k].AddText(female);
            this.nodes[i].options[k].AddText(male);
          }
          k += 1;
        }
      }
      i += 1;
    }
  }

  // "found/all" option ids of one file, for the log.
  public func Coverage(file: Int32) -> String {
    let i: Int32 = 0;
    let k: Int32;
    let found: Int32 = 0;
    let all: Int32 = 0;
    while i < ArraySize(this.nodes) {
      if this.nodes[i].file == file {
        k = 0;
        while k < ArraySize(this.nodes[i].options) {
          all += 1;
          if ArraySize(this.nodes[i].options[k].texts) > 0 {
            found += 1;
          }
          k += 1;
        }
      }
      i += 1;
    }
    return IntToString(found) + "/" + IntToString(all);
  }

  // The node whose options are on screen, or null. At least two options must
  // belong to the node (one if it only has one), so a lone short answer in some
  // other conversation is never taken for a marked one. Between nodes with the
  // same answers the one with more exact texts wins, then the shorter one.
  public func FindNode(const choices: script_ref<array<ListChoiceData>>) -> ref<JNANode> {
    let best: ref<JNANode>;
    let bestScore: Int32 = 0;
    let score: Int32;
    let hits: Int32;
    let exact: Int32;
    let found: Int32;
    let i: Int32 = 0;
    let c: Int32;
    while i < ArraySize(this.nodes) {
      hits = 0;
      exact = 0;
      c = 0;
      while c < ArraySize(Deref(choices)) {
        found = this.nodes[i].Find(Deref(choices)[c].localizedName);
        if found >= 0 {
          hits += 1;
          if this.nodes[i].options[found].HasText(Deref(choices)[c].localizedName) {
            exact += 1;
          }
        }
        c += 1;
      }
      score = hits * 10000 + exact * 100 - ArraySize(this.nodes[i].options);
      if hits >= Min(2, ArraySize(this.nodes[i].options)) && score > bestScore {
        best = this.nodes[i];
        bestScore = score;
      }
      i += 1;
    }
    return best;
  }
}

// Text without a leading "[Action]" tag, as the game's dialogue list splits it.
public func JNAPlain(text: String) -> String {
  let tag: String;
  let rest: String;
  if !StrBeginsWith(text, "[") || !StrSplitFirst(text, "]", tag, rest) {
    return text;
  }
  if StrBeginsWith(rest, " ") {
    return StrAfterFirst(rest, " ");
  }
  return rest;
}
