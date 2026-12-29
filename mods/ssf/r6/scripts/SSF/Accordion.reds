// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Journal with "Better Journal - Accordion List" (0.4.36, issue #191). That mod
// draws its own quest list on the journal's root widget and hides the game's
// list and type buttons, so SSF's usual place and filter have no effect there.
// With it SSF's search box sits in its title row and the text goes to its
// public search method (Compat.reds). Nothing here runs without that mod.
//
// Its widgets and callbacks are only addressed by name, so a version without
// one of them still compiles. No code of it is used.

module SortSearchFilter

public abstract class SSFAccordion {
  // The title row in the root's layout units: the "Show Completed" switch is
  // at (850, 195), 320 x 72. The box starts a gap after it, has its top and
  // height, and ends where the list's rows end (100 + 1750).
  public static func Left() -> Float = 1194.0;
  public static func Top() -> Float = 195.0;
  public static func Height() -> Float = 72.0;
  public static func Width() -> Float = 656.0;

  // What the other mod searches for: one piece of text, anywhere in a quest's
  // title, objectives or descriptions. SSF's words are joined with one space,
  // so they must stand next to each other there; quotes are dropped and
  // excluded words (-word) are left out, that mod cannot exclude.
  public static func Term(words: array<String>) -> String {
    let out: String = "";
    for word in words {
      out = StrLen(out) == 0 ? word : out + " " + word;
    }
    return out;
  }

  // The highest child index of that mod's widgets on the root, -1 if none.
  public static func TopIndex(root: wref<inkCompoundWidget>) -> Int32 {
    if !IsDefined(root) {
      return -1;
    }
    let names: array<CName> = [n"JA_ScrollViewport", n"JA_ScrollTrack", n"JA_ScrollThumb", n"JA_JournalTitle", n"JA_CompletedToggle"];
    let top: Int32 = -1;
    for name in names {
      top = Max(top, SSFLayout.ChildIndex(root, root.GetWidgetByPathName(name)));
    }
    return top;
  }

  // That mod's key handlers (arrows, Enter, Tab; Q / E / W / S over its list).
  // They do not know that a text box has the focus. The mouse wheel and the
  // clicks have handlers of their own, which stay.
  public static func SetKeys(journal: ref<inkGameController>, on: Bool) {
    if !IsDefined(journal) {
      return;
    }
    let handlers: array<CName> = [n"JA_OnPostInputRelease", n"JA_ScrollFixRelease"];
    for handler in handlers {
      if on {
        journal.RegisterToGlobalInputCallback(n"OnPostOnRelease", journal, handler);
      } else {
        journal.UnregisterFromGlobalInputCallback(n"OnPostOnRelease", journal, handler);
      }
    }
  }

  // A click's release: dropped when a key made it (F, Enter, pad A) while the
  // box is in use, or when it is the focus key itself. Never the mouse.
  public static func BlocksClick(mouse: Bool, inUse: Bool, focusKey: Bool) -> Bool {
    return !mouse && (inUse || focusKey);
  }

  // The click belongs to the left mouse button: its press was noted, and it is
  // still down (upAt < 0) or came up just now (another event of that release).
  public static func MouseStroke(pressed: Bool, upAt: Float, now: Float) -> Bool {
    return pressed && (upAt < 0.0 || now - upAt <= 0.1);
  }

  // From leaving the box to the list's keys, in seconds. The polls
  // (SSFToolbar.CountPoll) are the safety net: without typing, and with
  // Enter's release not seen.
  public static func KeysDelay() -> Float = 0.05;
  public static func IdlePolls() -> Int32 = 2;
  public static func HeldPolls() -> Int32 = 20;
}
