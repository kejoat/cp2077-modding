// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The toolbar on top of a list (DESIGN.md §3; 0.4.1: on top in every view,
// under the filter row or in it): Search > Sort > Filters with equal gaps,
// then the "shown / total" count at the right end (issue #15 feedback c).
// Search is a Codeware HubTextInput (the same atlas as the vanilla sort
// dropdown); Sort is the menu's own vanilla sort button, moved into the
// toolbar (and put back when the toolbar is removed while the menu stays
// open); Filters is SSF's button for the filters panel. Text lists (crafting,
// journal, database, shards) and the wardrobe have no Filters button. The
// cyberware chooser (0.3.0) and the messages (0.4.0) have no vanilla sort
// button: the toolbar draws one in the same look and opens SSF's own sort
// list under it (SSFSortList). One toolbar per pane.
//
// Timers (search debounce, count refresh, Esc handling) are ink animations
// on invisible helper widgets, so they run in paused menus and need no game
// instance. Input focus: click the box or press the focus key (Ctrl+F,
// Input Loader). Enter or a click elsewhere leaves the box and keeps the
// text; Esc clears it and leaves the box, and the menu stays open.
//
// 0.4.25 (issue #108): the search box and the Filters button can be switched
// off per screen (Mod Settings, Advanced). The toolbar then leaves them out,
// the remaining fields close up (SpaceFields: no gap before the first one),
// the focus key is not SSF's on that screen, and a toolbar with nothing left
// but the count (journal, database, shards without the box) is not attached.
//
// 0.4.35 (issue #189): the database and the shards have two more buttons after
// the search box, expand all and collapse all groups (Groups.reds).
//
// 0.4.36 (issue #191): the journal with Better Journal - Accordion List has the
// search box only, in that mod's title row; that mod's keys rest while the box
// is in use (Accordion.reds).

module SortSearchFilter

import Codeware.UI.*
// TextFlow, Selection, Caret, TextMeasurer (the search box's parts, issue #46)
import Codeware.UI.TextInput.*

public class SSFSearchInput extends HubTextInput {
  public let owner: wref<SSFToolbar>;

  public static func Make(owner: ref<SSFToolbar>) -> ref<SSFSearchInput> {
    let self: ref<SSFSearchInput> = new SSFSearchInput();
    self.owner = owner;
    self.CreateInstance();
    return self;
  }

  protected cb func OnFocusReceived(event: ref<inkEvent>) {
    super.OnFocusReceived(event);
    if IsDefined(this.owner) {
      this.owner.OnInputFocus(true);
    }
  }

  protected cb func OnFocusLost(event: ref<inkEvent>) {
    super.OnFocusLost(event);
    if IsDefined(this.owner) {
      this.owner.OnInputFocus(false);
    }
  }

  // Codeware clears the box on "unequip_item" (R and middle mouse). While
  // typing that would eat every R (risk R2), so it only works unfocused.
  // A click on the unfocused box focuses it.
  protected cb func OnReleaseKey(event: ref<inkPointerEvent>) {
    if event.IsAction(n"unequip_item") && this.IsFocused() {
      return;
    }
    if event.IsAction(n"click") && !this.IsFocused() {
      this.RequestSetFocus();
    }
    super.OnReleaseKey(event);
  }

  // 0.4.6 (issue #46): Codeware refuses a character when the box is full,
  // even when a selection would be replaced (Ctrl+A, then typing did
  // nothing), and a paste that does not fit deletes the selection and
  // inserts nothing. The selected text now counts as room: a character first
  // removes the selection (then Codeware inserts as usual), a paste is cut to
  // the room that is left (SSFTextRoom).
  protected func ProcessInputEvent(event: ref<inkKeyInputEvent>) {
    this.m_ssfCheckOffsets = true;
    if !IsDefined(event) {
      super.ProcessInputEvent(event);
      return;
    }
    if this.m_measurer.IsMeasuring() {
      // 0.4.9 (issue #62): Codeware lets Ctrl+X and Ctrl+V change the text
      // during a measure of several characters; the measure then writes past
      // the new text's end. They wait like the other edit keys.
      if event.IsControlDown() && (Equals(event.GetKey(), EInputKey.IK_X) || Equals(event.GetKey(), EInputKey.IK_V)) {
        return;
      }
      super.ProcessInputEvent(event);
      return;
    }
    if !event.IsControlDown() && !event.IsAltDown() && event.IsCharacter() {
      if this.m_text.IsFull() && !this.m_selection.IsEmpty() {
        this.SSFDeleteSelection();
      }
      super.ProcessInputEvent(event);
      return;
    }
    if event.IsControlDown() && Equals(event.GetKey(), EInputKey.IK_V) {
      let clip: String = GameInstance.GetInkSystem().GetClipboardText();
      let clipLength: Int32 = UTF8StrLen(clip);
      let selected: Int32 = this.m_selection.IsEmpty() ? 0
        : this.m_selection.GetRightPosition() - this.m_selection.GetLeftPosition();
      let room: Int32 = SSFTextRoom.Room(this.m_text.GetMaxLength(), this.m_text.GetLength(), selected);
      if clipLength > room && room > 0 {
        this.SSFPaste(UTF8StrLeft(clip, room));
        return;
      }
    }
    super.ProcessInputEvent(event);
  }

  private func SSFDeleteSelection() {
    let left: Int32 = this.m_selection.GetLeftPosition();
    this.m_text.DeleteCharRange(left, this.m_selection.GetRightPosition());
    this.m_caret.SetMaxPosition(this.m_text.GetLength());
    this.m_caret.SetPosition(left);
    this.m_selection.SetMaxPosition(this.m_text.GetLength());
    this.m_selection.Clear();
  }

  // 0.4.8 (issue #62): fast typing sometimes drew the cursor too far left.
  // Codeware 1.22.0 measures each new character's width (TextMeasurer,
  // cached per box); a character not in the cache is measured on the next
  // tick. A character typed during that tick is inserted, but the busy
  // measurer drops its measure request (TextMeasurer.IsMeasuring() is false
  // in this mode, so TextInput does not wait), its offset stays unknown and
  // every later character's offset starts from there: the cursor jumps back
  // and goes on from the wrong place. The text itself is right. SSF checks
  // the offsets after a key once the measurer is idle and, when they are
  // broken, measures the whole text again (from the cache, so in one go).
  private let m_ssfCheckOffsets: Bool;
  private let m_ssfRepairedText: String;
  // hold ticks the measurer has been busy on one position (SSFMeasureGuard, 0.4.9)
  private let m_ssfBusyTicks: Int32;
  private let m_ssfBusyAt: Int32;

  protected cb func OnHoldTick(anim: ref<inkAnimProxy>) {
    super.OnHoldTick(anim);
    if this.SSFMeasuring() {
      // a long text is measured one new character per tick: only ticks
      // without progress count
      let at: Int32 = this.m_measurer.GetTargetPosition();
      if at != this.m_ssfBusyAt {
        this.m_ssfBusyAt = at;
        this.m_ssfBusyTicks = 0;
      }
      this.m_ssfBusyTicks += 1;
      if SSFMeasureGuard.Stuck(this.m_ssfBusyTicks) {
        this.m_ssfBusyTicks = 0;
        this.SSFRecoverMeasurer();
      }
      return;
    }
    this.m_ssfBusyTicks = 0;
    if this.m_ssfCheckOffsets {
      this.m_ssfCheckOffsets = false;
      this.SSFRepairOffsets();
    }
  }

  // 0.4.9 (issue #62): "the cursor no longer goes back". A character whose
  // measured width stays 0 keeps Codeware's TextMeasurer busy for good; in the
  // all-characters pass of the repair below its IsMeasuring() then stays
  // true, and Codeware refuses typing, Backspace, Delete, the arrows, Home
  // and End until the menu is closed. A measurer busy for
  // SSFMeasureGuard.StuckTicks is replaced by a new one; the first character
  // without a width gets an estimated one and the characters after it are
  // measured again.
  private func SSFRecoverMeasurer() {
    let old: ref<TextMeasurer> = this.m_measurer;
    let stuckText: String = IsDefined(old) ? old.GetTargetText() : "";
    let stuckAt: Int32 = IsDefined(old) ? old.GetTargetPosition() : 0;
    this.SSFReplaceMeasurer();
    let n: Int32 = this.m_text.GetLength();
    let offsets: array<Float>;
    let i: Int32 = 1;
    while i <= n {
      ArrayPush(offsets, this.m_text.GetCharOffset(i));
      i += 1;
    }
    let k: Int32 = SSFMeasureGuard.FirstUnknown(offsets);
    if k > 0 {
      this.m_text.SetCharWidth(k, SSFMeasureGuard.Estimate(this.m_text.GetFontSize()));
      if k < n {
        this.m_measurer.MeasureSpan(this.m_text.GetText(), k + 1, n - k - 1);
      }
    }
    this.UpdateLayout();
    SSFDebug("search box: measurer stuck (target " + IntToString(stuckAt) + " of " + IntToString(UTF8StrLen(stuckText))
      + " characters), replaced; first unknown offset " + IntToString(k) + " of " + IntToString(n) + ", caret "
      + IntToString(this.m_caret.GetPosition()));
  }

  // A new measurer in place of the old one (callbacks moved, old widget
  // removed). Used by the watchdog and before a text is set while the old
  // one still measures the previous text.
  private func SSFReplaceMeasurer() {
    let old: ref<TextMeasurer> = this.m_measurer;
    if IsDefined(old) {
      old.UnregisterFromCallback(n"OnTextMeasured", this, n"OnTextMeasured");
      old.UnregisterFromCallback(n"OnCharMeasured", this, n"OnTextMeasured");
      let oldRoot: wref<inkWidget> = old.GetRootWidget();
      if IsDefined(oldRoot) && IsDefined(this.m_root) {
        this.m_root.RemoveChild(oldRoot);
      }
    }
    let fresh: ref<TextMeasurer> = TextMeasurer.Create();
    fresh.Reparent(this.m_root);
    fresh.CopyTextSettings(this.m_text);
    fresh.RegisterToCallback(n"OnTextMeasured", this, n"OnTextMeasured");
    fresh.RegisterToCallback(n"OnCharMeasured", this, n"OnTextMeasured");
    this.m_measurer = fresh;
    this.m_ssfBusyTicks = 0;
  }

  // 0.4.9 (issue #62): a measure still running for the old text would write
  // its widths into the new one (positions past its end): a new measurer first.
  public func SetText(text: String) {
    if this.SSFMeasuring() {
      this.SSFReplaceMeasurer();
      SSFDebug("search box: text set during a measure, measurer replaced");
    }
    super.SetText(text);
  }

  // The measurer's hidden text holds the text being measured and is emptied
  // when a measure is done.
  private func SSFMeasuring() -> Bool {
    if !IsDefined(this.m_measurer) {
      return false;
    }
    let shadow: ref<inkText> = this.m_measurer.GetRootWidget() as inkText;
    return IsDefined(shadow) && StrLen(shadow.GetText()) > 0;
  }

  private func SSFRepairOffsets() {
    let n: Int32 = this.m_text.GetLength();
    if n <= 0 {
      return;
    }
    let offsets: array<Float>;
    let i: Int32 = 1;
    while i <= n {
      ArrayPush(offsets, this.m_text.GetCharOffset(i));
      i += 1;
    }
    let text: String = this.m_text.GetText();
    // once per text: a character that really has no width must not cause a
    // new measure on every key
    if !SSFTextOffsets.Broken(offsets) || Equals(text, this.m_ssfRepairedText) {
      return;
    }
    this.m_ssfRepairedText = text;
    let caret: Int32 = this.m_caret.GetPosition();
    this.m_text.SetText(text);
    this.m_measurer.MeasureAllChars(text);
    this.m_caret.SetMaxPosition(n);
    this.m_caret.SetPosition(caret);
    this.m_selection.SetMaxPosition(n);
    this.UpdateLayout();
    SSFDebug("search box: character offsets re-measured (fast typing), caret " + IntToString(caret) + " of " + IntToString(n));
  }

  // 0.4.8 (issue #43): another height (journal: the type buttons'), with the
  // text centred as Codeware does it for its 80 (font 38, 18 side padding).
  public func SSFSetHeight(h: Float) {
    if h <= 0.0 || !IsDefined(this.m_root) {
      return;
    }
    this.m_root.SetHeight(h);
    if IsDefined(this.m_wrapper) {
      this.m_wrapper.SetMargin(inkMargin(18.0, (h - 38.0) / 2.0 - 1.0, 18.0, 0.0));
    }
  }

  // Codeware's own paste steps with a text that fits.
  private func SSFPaste(text: String) {
    let length: Int32 = UTF8StrLen(text);
    if length <= 0 {
      return;
    }
    if !this.m_selection.IsEmpty() {
      this.SSFDeleteSelection();
    }
    let position: Int32 = this.m_caret.GetPosition();
    this.m_text.InsertTextAt(position, text);
    this.m_caret.SetMaxPosition(this.m_text.GetLength());
    this.m_caret.SetPosition(position + length);
    this.m_selection.SetMaxPosition(this.m_text.GetLength());
    this.m_measurer.MeasureSpan(this.m_text.GetText(), position, length);
  }

  protected cb func OnInputKey(event: ref<inkKeyInputEvent>) {
    if Equals(event.GetAction(), EInputAction.IACT_Press) && Equals(event.GetKey(), EInputKey.IK_Enter) {
      if IsDefined(this.owner) {
        this.owner.NoteEnter();
        this.owner.EndTyping();
      }
      return;
    }
    if Equals(event.GetAction(), EInputAction.IACT_Press) && NotEquals(event.GetKey(), EInputKey.IK_LeftMouse) && IsDefined(this.owner) {
      this.owner.ForgetMouse();
    }
    super.OnInputKey(event);
  }

  // 0.4.36 (issue #191): the menu's release of F was blocked. If that also
  // keeps the box from seeing it, Codeware would repeat the letter.
  public func SSFReleaseClickKey() {
    if IsDefined(this.m_lastInputEvent) && Equals(this.m_lastInputEvent.GetKey(), EInputKey.IK_F) {
      this.m_lastInputEvent = null;
    }
  }

  protected cb func OnHoverOver(event: ref<inkPointerEvent>) -> Bool {
    if IsDefined(this.owner) {
      this.owner.OnHovered();
    }
    return super.OnHoverOver(event);
  }
}

// Where a toolbar goes in a vanilla layout. Built by the adapters.
public enum SSFPlace {
  // appended to a panel (backpack category row, database category row)
  Append = 0,
  // inserted into a panel at `index` (vendor / stash header, journal, crafting,
  // item chooser, wardrobe, cyberware chooser)
  Insert = 1,
  // anchored to the right edge of a canvas (fallback)
  CanvasRight = 2,
  // top left of a canvas; `push` is moved down to make room (shards)
  CanvasTop = 3,
  // inserted into a vertical panel before `index` but drawn over the row
  // above it (journal quests): negative margins cancel the toolbar's height
  Overlay = 4
}

public class SSFPlacement {
  public let parent: wref<inkCompoundWidget>;
  public let mode: SSFPlace;
  public let index: Int32;
  public let rightMargin: Float;
  public let topMargin: Float;
  // CanvasTop mode (journal with the accordion list, 0.4.36): left edge, and
  // the search box's height (0 = Codeware's 80)
  public let leftMargin: Float;
  public let boxHeight: Float;
  // Insert mode: gap under the toolbar (cyberware chooser, wardrobe)
  public let bottomMargin: Float;
  public let flyoutHost: wref<inkCompoundWidget>;
  // vanilla widgets whose top margin is changed while the toolbar is there
  // (AddPush; the list or the filter row moves)
  public let push: array<wref<inkWidget>>;
  public let pushTop: array<Float>;
  // vanilla widgets that get shrinkBy shorter while the toolbar is there
  // (AddShrink; the list under the new row keeps its bottom edge)
  public let shrink: array<wref<inkWidget>>;
  public let shrinkBy: Float;
  // vanilla widgets hidden while the toolbar is there (AddHide; the vendor
  // and stash panes' own "Filters" / "Sorting" labels, 0.4.27, issue #155)
  public let hide: array<wref<inkWidget>>;
  // > 0: the toolbar must fit this width (the search box gets narrower)
  public let maxWidth: Float;
  // Overlay mode: height of the row the toolbar is drawn over
  public let rowHeight: Float;
  // The count goes first (left of the search box)
  public let countLeft: Bool;
  // Overlay (journal, 0.4.6, issue #43): the row to stay clear of, its
  // buttons (for the game's gap between them) and a large fixed-size widget
  // for the scale; re-measured on the count poll
  public let fitRow: wref<inkCompoundWidget>;
  public let fitButtons: wref<inkCompoundWidget>;
  public let fitScale: wref<inkWidget>;
  // Append mode (backpack, 0.4.15, issue #77): the game's button grid. The
  // toolbar's gaps then equal the gap between the game's buttons, measured on
  // the count poll.
  public let gridRow: wref<inkCompoundWidget>;
  // 0.4.32 (issue #183): the fixed width that row shares with the toolbar, and
  // the vanilla widget with the item list that makes room when the toolbar
  // gets a row of its own (SSFToolbar.FitButtons)
  public let rowWidth: Float;
  public let rowList: wref<inkWidget>;
  // 0.4.33 (issue #186, crafting): the list's holder beside the toolbar and
  // the tab's root. Another mod can rebuild the tab after the toolbar went in;
  // then the toolbar goes and the sort button returns (CheckPlace).
  public let watchHolder: wref<inkWidget>;
  public let watchTop: wref<inkWidget>;

  // At most this many pushed or shrunk widgets per toolbar.
  public static func MaxWidgets() -> Int32 = 8;

  public static func Make(parent: wref<inkCompoundWidget>, mode: SSFPlace, flyoutHost: wref<inkCompoundWidget>) -> ref<SSFPlacement> {
    let p: ref<SSFPlacement> = new SSFPlacement();
    p.parent = parent;
    p.mode = mode;
    p.index = -1;
    p.flyoutHost = flyoutHost;
    return p;
  }

  public func AddPush(w: wref<inkWidget>, top: Float) {
    if IsDefined(w) && ArraySize(this.push) < SSFPlacement.MaxWidgets() {
      ArrayPush(this.push, w);
      ArrayPush(this.pushTop, top);
    }
  }

  public func AddHide(w: wref<inkWidget>) {
    if IsDefined(w) && ArraySize(this.hide) < SSFPlacement.MaxWidgets() {
      ArrayPush(this.hide, w);
    }
  }

  public func AddShrink(w: wref<inkWidget>) {
    if IsDefined(w) && ArraySize(this.shrink) < SSFPlacement.MaxWidgets() {
      ArrayPush(this.shrink, w);
    }
  }
}

public class SSFToolbar extends inkCustomController {
  private let m_pane: ref<SSFPane>;
  private let m_owner: wref<inkGameController>;
  private let m_preferred: Bool;
  private let m_showSearch: Bool;
  private let m_showFilters: Bool;
  private let m_showGroups: Bool;
  // the count sits left of the box (Overlay with countLeft)
  private let m_countLeft: Bool;
  private let m_attached: Bool;
  private let m_panel: wref<inkHorizontalPanel>;
  private let m_input: ref<SSFSearchInput>;
  // the vanilla sort button while it sits in the toolbar, and where it came from
  private let m_sort: wref<inkWidget>;
  private let m_sortParent: wref<inkCompoundWidget>;
  private let m_sortIndex: Int32;
  private let m_sortMargin: inkMargin;
  private let m_sortHAlign: inkEHorizontalAlign;
  private let m_sortVAlign: inkEVerticalAlign;
  private let m_sortVisible: Bool;
  // vanilla widgets moved or shrunk for the toolbar row, and their old values
  private let m_push: array<wref<inkWidget>>;
  private let m_pushMargin: array<inkMargin>;
  private let m_shrink: array<wref<inkWidget>>;
  private let m_shrinkHeight: array<Float>;
  // vanilla widgets hidden for the toolbar, and whether each was visible
  private let m_hide: array<wref<inkWidget>>;
  private let m_hideVisible: array<Bool>;
  private let m_hideAffects: array<Bool>;
  private let m_maxWidth: Float;
  private let m_filterButton: wref<inkCanvas>;
  private let m_filterFrame: wref<inkImage>;
  private let m_filterLabel: wref<inkText>;
  private let m_filterHovered: Bool;
  // expand / collapse all groups (database, shards) and their tooltip
  private let m_expand: ref<SSFGroupButton>;
  private let m_collapse: ref<SSFGroupButton>;
  private let m_tip: ref<SSFButtonTip>;
  private let m_count: wref<inkText>;
  // SSF's own sort button (panes without a vanilla one, see SSFPane.OwnSort)
  private let m_ownSort: wref<inkCanvas>;
  private let m_ownSortFrame: wref<inkImage>;
  private let m_ownSortLabel: wref<inkText>;
  private let m_ownSortHovered: Bool;
  // m_flyout holds the Filters panel or, when this is set, the sort list
  private let m_flyoutIsSort: Bool;
  private let m_debounceTimer: wref<inkRectangle>;
  private let m_countTimer: wref<inkRectangle>;
  private let m_escapeTimer: wref<inkRectangle>;
  private let m_focusTimer: wref<inkRectangle>;
  private let m_focusProxy: ref<inkAnimProxy>;
  private let m_focusTicks: Int32;
  // 0.4.4 / 0.4.6 (issue #42): from the Ctrl+F press until shortly after the
  // key's release (SSFFocusWindow) this counts as typing, so the guard blocks
  // the vanilla action on F on the press and on the release (owner ate food
  // on Ctrl+F in the backpack). 0.4.4 ended the window as soon as the focus
  // was in; with nothing selected in the grid the F release still went to the
  // hovered item, which used it and took the focus away.
  private let m_focusPending: Bool;
  private let m_focusKeyReleased: Bool;
  private let m_focusAfterRelease: Int32;
  // Codeware's raw key event (Input/Key) is registered while attached
  private let m_keyHook: Bool;
  private let m_debounceProxy: ref<inkAnimProxy>;
  private let m_countProxy: ref<inkAnimProxy>;
  // 0.4.10 (issue #71): a refilter the game does not do (pill <-> burger)
  private let m_refilterTimer: wref<inkRectangle>;
  private let m_refilterProxy: ref<inkAnimProxy>;
  private let m_refilterPending: Bool;
  private let m_escapeProxy: ref<inkAnimProxy>;
  private let m_countPending: Bool;
  private let m_escapePending: Bool;
  private let m_applyingSearch: Bool;
  private let m_flyout: ref<SSFFlyout>;
  private let m_flyoutHost: wref<inkCompoundWidget>;
  // Overlay fit (0.4.6, issue #43), see SSFPlacement.fitRow
  private let m_fitRow: wref<inkCompoundWidget>;
  private let m_fitButtons: wref<inkCompoundWidget>;
  private let m_fitScale: wref<inkWidget>;
  private let m_fitHolder: wref<inkWidget>;
  private let m_fitted: Bool;
  // 0.4.8 (issue #43): the overlay's row height and right margin from the
  // placement, and what the refit applied on top (shift right, box height,
  // vertical offset)
  private let m_overlayRow: Float;
  private let m_overlayRight: Float;
  private let m_fitShift: Float;
  private let m_fitHeight: Float;
  private let m_fitDy: Float;
  // 0.4.15 (issue #77): the gap between the toolbar's fields (Gap() unless the
  // placement has a game button grid to take it from) and that grid
  private let m_gap: Float;
  private let m_edgeGrid: wref<inkCompoundWidget>;
  // 0.4.32 (issue #183): the row's width, the game buttons it was fitted for,
  // the item list's widget and what it is pushed down by; m_ownRow = the
  // toolbar sits under the button row (until the menu is opened again)
  private let m_edgeWidth: Float;
  private let m_edgeButtons: Int32;
  private let m_edgeList: wref<inkWidget>;
  private let m_edgePush: Float;
  private let m_ownRow: Bool;
  // the debug notes of the fit already written (one line per kind)
  private let m_edgeNotes: array<Int32>;
  // the place to watch (0.4.33, issue #186, SSFPlacement.watchTop)
  private let m_watched: Bool;
  private let m_watchColumn: wref<inkWidget>;
  private let m_watchHolder: wref<inkWidget>;
  private let m_watchTop: wref<inkWidget>;
  // 0.4.31 (issue #183): the toolbar offset X / Y settings, read in Attach.
  // They are part of the panel's margins; the refits take them off what they
  // measure and put them back on what they write.
  private let m_offsetX: Float;
  private let m_offsetY: Float;
  // 0.4.36 (issue #191), only with SSFPane.accordion: that mod's key handlers
  // are off, Enter left the box and is still down, polls since the box was
  // left, the left mouse button went down and its click is still to come,
  // times raised above its widgets
  private let m_keysPaused: Bool;
  private let m_enterDown: Bool;
  private let m_idlePolls: Int32;
  private let m_mouseStroke: Bool;
  // when that button's release was seen (engine time, -1 = still down)
  private let m_mouseUpAt: Float;
  private let m_keysTimer: wref<inkRectangle>;
  private let m_keysProxy: ref<inkAnimProxy>;
  private let m_raises: Int32;

  public static func Create(pane: ref<SSFPane>, owner: ref<inkGameController>, preferred: Bool) -> ref<SSFToolbar> {
    let self: ref<SSFToolbar> = new SSFToolbar();
    self.m_pane = pane;
    self.m_owner = owner;
    self.m_preferred = preferred;
    self.m_showSearch = pane.ShowsSearch();
    self.m_showFilters = pane.ShowsFilters();
    self.m_showGroups = pane.ShowsGroups();
    self.CreateInstance();
    pane.SetToolbar(self);
    return self;
  }

  public static func Font() -> String = "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily";

  // The equal gap between Search, Sort, Filters and the count.
  public static func Gap() -> Float = 24.0;
  // 0.4.15 (issue #77): the backpack's filter buttons are 140 wide with the
  // grid's child padding of 8 between them (backpack.inkwidget, `grid`).
  public static func IconButtonWidth() -> Float = 140.0;
  public static func IconGap() -> Float = 8.0;

  // The gap between two neighbouring game buttons from the distance of their
  // left edges (layout units); IconGap() when it looks wrong.
  public static func IconGapOf(pitch: Float) -> Float {
    let g: Float = pitch - SSFToolbar.IconButtonWidth();
    return (g >= 0.0 && g <= 40.0) ? g : SSFToolbar.IconGap();
  }

  // 0.4.32 (issue #183): what the game's buttons leave of the row, a gap after
  // the last one included (pitch = button + gap).
  public static func RowRoom(rowWidth: Float, buttons: Int32, pitch: Float) -> Float {
    return rowWidth - Cast<Float>(Max(buttons, 0)) * pitch;
  }

  // The narrowest toolbar: the box at MinBoxWidth (when there is one), the sort
  // button (0 = none), Filters and the room kept for the count.
  public static func RowNeeds(box: Bool, sortWidth: Float, filters: Bool, gap: Float) -> Float {
    let w: Float = SSFToolbar.CountReserve();
    if box {
      w += SSFToolbar.MinBoxWidth() + gap;
    }
    if sortWidth > 0.0 {
      w += sortWidth + gap;
    }
    if filters {
      w += SSFToolbar.FilterWidth() + gap;
    }
    return w;
  }

  // The backpack's header (backpack.inkwidget) when no width was found.
  public static func BackpackRowWidth() -> Float = 2720.0;
  // The toolbar's own row in the backpack. The buttons end 88 units above the
  // item list: 14 + 80 (toolbar) + 14, so the list goes down by 20. Without
  // the list's widget nothing moves and the toolbar stays inside the 88.
  public static func OwnRowTop(listFound: Bool) -> Float {
    return listFound ? 14.0 : 4.0;
  }
  public static func OwnRowPush() -> Float = 20.0;

  // The list's push for a measured gap between the toolbar's bottom and the
  // list's top: more when the list would be touched, never less, at most 200;
  // unchanged when the measure looks wrong.
  public static func OwnRowPushFor(current: Float, gap: Float) -> Float {
    if gap >= 8.0 || gap < -200.0 {
      return current;
    }
    return MinF(200.0, current + 12.0 - gap);
  }
  public static func FilterWidth() -> Float = 260.0;
  public static func OwnSortWidth() -> Float = 380.0;
  public static func CountWidth() -> Float = 180.0;
  public static func CountReserve() -> Float = 180.0;
  public static func MinBoxWidth() -> Float = 220.0;
  public static func RowHeight() -> Float = 74.0;

  // Overlay: height of the row below which the toolbar sits (80 if unknown).
  public static func OverlayRowHeight(measured: Float) -> Float {
    return measured > 20.0 ? measured : 80.0;
  }

  // Overlay: gap between the toolbar's right edge and the holder's, so that
  // it ends at the scroll bar (0 if the measure looks wrong).
  public static func OverlayRightMargin(holderWidth: Float, barRight: Float) -> Float {
    let m: Float = holderWidth - barRight;
    return (m > 0.0 && m < 400.0) ? m : 0.0;
  }

  // Overlay: room between the end of the tab row (plus a gap) and the
  // scroll bar (0.4.4); the fallback when a measure looks wrong.
  public static func OverlayMaxWidth(barRight: Float, tabsRight: Float, fallback: Float) -> Float {
    let room: Float = barRight - tabsRight - SSFToolbar.Gap() * 2.0;
    if tabsRight <= 0.0 || barRight <= tabsRight || room < 300.0 || room > 1600.0 {
      return fallback;
    }
    return room;
  }

  // 0.4.6 (issue #43): the toolbar's width so that its left edge sits the
  // game's tab gap after the row's last visible part; its right edge stays.
  // The fallback (no change) when a measure looks wrong.
  public static func OverlayFitWidth(toolbarRight: Float, tabsRight: Float, gap: Float, fallback: Float) -> Float {
    let room: Float = toolbarRight - tabsRight - SSFToolbar.TabGap(gap);
    if tabsRight <= 0.0 || toolbarRight <= tabsRight || room < 300.0 || room > 1600.0 {
      return fallback;
    }
    return room;
  }

  // The measured gap between two type buttons, or Gap() when unknown.
  public static func TabGap(measured: Float) -> Float {
    return (measured >= 0.0 && measured <= 100.0) ? measured : SSFToolbar.Gap();
  }

  // Margins that put the toolbar (RowHeight high) over the row above it and
  // use no height: top + height + bottom = 0.
  public static func OverlayMargin(rowHeight: Float, right: Float) -> inkMargin {
    let h: Float = SSFToolbar.RowHeight();
    return inkMargin(0.0, -(rowHeight + h) * 0.5, right, (rowHeight - h) * 0.5);
  }

  // 0.4.8 (issue #43, owner's mockup): the same with the toolbar's real
  // height h (the box's) and moved down by dy: still top + h + bottom = 0.
  public static func OverlayMarginAt(rowHeight: Float, right: Float, h: Float, dy: Float) -> inkMargin {
    return inkMargin(0.0, -(rowHeight + h) * 0.5 + dy, right, (rowHeight - h) * 0.5 - dy);
  }

  // 0.4.31 (issue #183): a margin moved by the toolbar offset (x right, y
  // down). In a panel the opposite side gives back what the near side takes,
  // so the toolbar uses the same room as without an offset and nothing after
  // it moves. Margins, not SetTranslation: the game's menu animations set the
  // translation of whatever widget sits at their child index (backpack_intro
  // ends at translation 0 on the toolbar's place in the category row).
  public static func OffsetMargin(base: inkMargin, x: Float, y: Float) -> inkMargin {
    return inkMargin(base.left + x, base.top + y, base.right - x, base.bottom - y);
  }

  // The same for a canvas child: only the sides its anchor is placed by
  // (left or right, and top).
  public static func OffsetCanvasMargin(base: inkMargin, x: Float, y: Float, rightAnchored: Bool) -> inkMargin {
    return inkMargin(rightAnchored ? base.left : base.left + x, base.top + y, rightAnchored ? base.right - x : base.right, base.bottom);
  }

  // How far the toolbar moves right so that the gap after the [D] hint is
  // about one type button wide (it was the game's tab gap): button width
  // minus that gap, 0 .. 400; 150 when the button could not be measured.
  public static func OverlayShift(buttonWidth: Float, tabGap: Float) -> Float {
    if buttonWidth < 40.0 || buttonWidth > 600.0 {
      return 150.0;
    }
    return MinF(400.0, MaxF(0.0, buttonWidth - tabGap));
  }

  // The box height that matches the type buttons (Codeware's 80 when the
  // measure looks wrong).
  public static func OverlayBoxHeight(buttonHeight: Float) -> Float {
    return (buttonHeight >= 40.0 && buttonHeight <= 120.0) ? buttonHeight : 80.0;
  }

  // The new vertical offset so the box top meets the buttons' top; the old
  // one when the difference is under a pixel or the result looks wrong.
  public static func OverlayDy(current: Float, buttonTop: Float, boxTop: Float) -> Float {
    let d: Float = buttonTop - boxTop;
    if AbsF(d) < 1.0 || AbsF(current + d) > 100.0 {
      return current;
    }
    return current + d;
  }

  // ------------------------------------------------------------ layout

  protected cb func OnCreate() {
    let s: ref<SSFSettings> = SSFService.Get().GetSettings();
    this.m_gap = SSFToolbar.Gap();
    let panel: ref<inkHorizontalPanel> = new inkHorizontalPanel();
    panel.SetName(n"ssf_toolbar");
    panel.SetFitToContent(true);
    panel.SetVAlign(inkEVerticalAlign.Center);
    this.m_panel = panel;

    if this.m_showSearch {
      let input: ref<SSFSearchInput> = SSFSearchInput.Make(this);
      input.SetName(n"ssf_search");
      input.SetDefaultText("Search");
      input.SetMaxLength(64);
      input.SetWidth(Cast<Float>(s.boxWidth));
      input.Reparent(panel);
      input.RegisterToCallback(n"OnInput", this, n"OnSearchInput");
      this.m_input = input;
    }

    if this.m_pane.OwnSort() {
      this.m_ownSort = this.MakeSortButton(panel);
    }

    if this.m_showFilters {
      this.m_filterButton = this.MakeFilterButton(panel);
    }

    if this.m_showGroups {
      this.m_expand = SSFGroupButton.Make(this, panel, true);
      this.m_collapse = SSFGroupButton.Make(this, panel, false);
    }

    let count: ref<inkText> = new inkText();
    count.SetName(n"ssf_count");
    count.SetFontFamily(SSFToolbar.Font());
    count.SetFontStyle(n"Medium");
    count.SetFontSize(34);
    // fixed box, left-aligned text: "571 / 571" and "0 / 571" must not move
    // the row (wide enough for "9999 / 9999")
    count.SetFitToContent(false);
    count.SetSize(Vector2(SSFToolbar.CountWidth(), 48.0));
    count.SetHAlign(inkEHorizontalAlign.Left);
    count.SetVAlign(inkEVerticalAlign.Center);
    count.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    count.BindProperty(n"tintColor", n"MainColors.Red");
    // the accordion list does not tell how many quests it shows
    count.SetVisible(s.showCount && !this.InAccordion());
    count.Reparent(panel, -1);
    this.m_count = count;

    this.m_debounceTimer = this.MakeTimerWidget(panel, n"ssf_t1");
    this.m_countTimer = this.MakeTimerWidget(panel, n"ssf_t2");
    this.m_escapeTimer = this.MakeTimerWidget(panel, n"ssf_t3");
    this.m_focusTimer = this.MakeTimerWidget(panel, n"ssf_t4");
    this.m_refilterTimer = this.MakeTimerWidget(panel, n"ssf_t5");
    if this.InAccordion() {
      this.m_keysTimer = this.MakeTimerWidget(panel, n"ssf_t6");
    }

    this.SpaceFields();
    this.SetRootWidget(panel);
    this.UpdateFilterLabel();
    this.UpdateSortLabel();
  }

  private func MakeTimerWidget(parent: ref<inkCompoundWidget>, name: CName) -> wref<inkRectangle> {
    let r: ref<inkRectangle> = new inkRectangle();
    r.SetName(name);
    r.SetSize(Vector2(0.0, 0.0));
    r.SetOpacity(0.0);
    r.SetInteractive(false);
    r.Reparent(parent, -1);
    return r;
  }

  // Same size and parts as the vanilla sort button (432 x 74 there).
  private func MakeFilterButton(parent: ref<inkCompoundWidget>) -> wref<inkCanvas> {
    let button: ref<inkCanvas> = new inkCanvas();
    button.SetName(n"ssf_filters");
    button.SetSize(Vector2(SSFToolbar.FilterWidth(), 74.0));
    button.SetVAlign(inkEVerticalAlign.Center);
    button.SetInteractive(true);
    SSFInk.Image(button, n"bg", n"sorting_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61, SSFInk.SortGrid());
    this.m_filterFrame = SSFInk.Image(button, n"frame", n"sorting_fg", n"MainColors.Fullscreen_SecondaryBackground4", 1.0, SSFInk.SortGrid());
    let label: ref<inkText> = new inkText();
    label.SetName(n"label");
    label.SetFontFamily(SSFToolbar.Font());
    label.SetFontStyle(n"Medium");
    label.SetFontSize(34);
    label.SetLetterCase(textLetterCase.UpperCase);
    label.SetAnchor(inkEAnchor.Centered);
    label.SetAnchorPoint(Vector2(0.5, 0.5));
    label.SetFitToContent(true);
    label.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    label.BindProperty(n"tintColor", n"MainColors.Red");
    label.Reparent(button, -1);
    this.m_filterLabel = label;
    button.RegisterToCallback(n"OnRelease", this, n"OnFilterButtonRelease");
    button.RegisterToCallback(n"OnHoverOver", this, n"OnFilterButtonHoverOver");
    button.RegisterToCallback(n"OnHoverOut", this, n"OnFilterButtonHoverOut");
    button.Reparent(parent, -1);
    return button;
  }

  // SSF's sort button: the vanilla sort button's size class and parts, the
  // chosen sort as its label.
  private func MakeSortButton(parent: ref<inkCompoundWidget>) -> wref<inkCanvas> {
    let button: ref<inkCanvas> = new inkCanvas();
    button.SetName(n"ssf_sort");
    button.SetSize(Vector2(SSFToolbar.OwnSortWidth(), 74.0));
    button.SetVAlign(inkEVerticalAlign.Center);
    button.SetInteractive(true);
    SSFInk.Image(button, n"bg", n"sorting_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61, SSFInk.SortGrid());
    this.m_ownSortFrame = SSFInk.Image(button, n"frame", n"sorting_fg", n"MainColors.Fullscreen_SecondaryBackground4", 1.0, SSFInk.SortGrid());
    let label: ref<inkText> = new inkText();
    label.SetName(n"label");
    label.SetFontFamily(SSFToolbar.Font());
    label.SetFontStyle(n"Medium");
    label.SetFontSize(34);
    label.SetLetterCase(textLetterCase.UpperCase);
    label.SetAnchor(inkEAnchor.CenterLeft);
    label.SetAnchorPoint(Vector2(0.0, 0.5));
    label.SetMargin(inkMargin(30.0, 0.0, 0.0, 0.0));
    label.SetFitToContent(true);
    label.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    label.BindProperty(n"tintColor", n"MainColors.Red");
    label.Reparent(button, -1);
    this.m_ownSortLabel = label;
    button.RegisterToCallback(n"OnRelease", this, n"OnSortButtonRelease");
    button.RegisterToCallback(n"OnHoverOver", this, n"OnSortButtonHoverOver");
    button.RegisterToCallback(n"OnHoverOut", this, n"OnSortButtonHoverOut");
    button.Reparent(parent, -1);
    return button;
  }

  public func UpdateSortLabel() {
    if IsDefined(this.m_ownSortLabel) {
      this.m_ownSortLabel.SetText(SSFSortIds.PaneLabel(this.m_pane.id, this.m_pane.query.sortId, true));
    }
  }

  protected cb func OnSortButtonRelease(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") {
      this.PlaySound(n"Button", n"OnPress");
      this.ToggleSortList();
      evt.Handle();
    }
    return false;
  }

  protected cb func OnSortButtonHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.m_ownSortHovered = true;
    this.OnHovered();
    if IsDefined(this.m_ownSortFrame) {
      this.m_ownSortFrame.BindProperty(n"tintColor", n"MainColors.Red");
    }
    return false;
  }

  protected cb func OnSortButtonHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.m_ownSortHovered = false;
    if IsDefined(this.m_ownSortFrame) {
      this.m_ownSortFrame.BindProperty(n"tintColor", n"MainColors.Fullscreen_SecondaryBackground4");
    }
    return false;
  }

  // ------------------------------------------------------------ sort button

  // Moves the menu's vanilla sort button into the toolbar, between Search and
  // Filters. The button keeps its controller and callbacks (it is the same
  // widget); only its parent, margin and alignment change. RestoreSort puts
  // it back exactly where it was.
  public func AdoptSort(button: wref<inkWidget>) {
    let panel: ref<inkHorizontalPanel> = this.m_panel;
    if !IsDefined(button) || !IsDefined(panel) || IsDefined(this.m_sort) {
      return;
    }
    let parent: wref<inkCompoundWidget> = button.GetParentWidget() as inkCompoundWidget;
    if !IsDefined(parent) {
      return;
    }
    this.m_sortParent = parent;
    this.m_sortIndex = SSFLayout.ChildIndex(parent, button);
    this.m_sortMargin = button.GetMargin();
    this.m_sortHAlign = button.GetHAlign();
    this.m_sortVAlign = button.GetVAlign();
    this.m_sortVisible = button.IsVisible();
    // right after the search box, or first without one (issue #108)
    button.Reparent(panel, this.SortSlot());
    button.SetHAlign(inkEHorizontalAlign.Left);
    button.SetVAlign(inkEVerticalAlign.Center);
    button.SetVisible(true);
    this.m_sort = button;
    this.SpaceFields();
    this.FitWidth(this.m_maxWidth);
  }

  // The panel index of the adopted sort button: after the search box (and
  // after the count when it sits left of the box), else first.
  private func SortSlot() -> Int32 {
    let slot: Int32 = 0;
    if IsDefined(this.m_input) {
      slot += 1;
    }
    if this.m_countLeft {
      slot += 1;
    }
    return slot;
  }

  // The gap goes before every field but the first, so a toolbar without the
  // search box (issue #108) starts at its first button. Order in the panel:
  // [count, when left of the box] search box, sort (the game's or SSF's own),
  // Filters, expand / collapse all, count.
  private func SpaceFields() {
    let first: Bool = !IsDefined(this.m_input);
    if IsDefined(this.m_sort) {
      this.m_sort.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));
      first = false;
    }
    if IsDefined(this.m_ownSort) {
      this.m_ownSort.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));
      first = false;
    }
    if IsDefined(this.m_filterButton) {
      this.m_filterButton.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));
      first = false;
    }
    if IsDefined(this.m_expand) && IsDefined(this.m_collapse) {
      this.m_expand.root.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));
      this.m_collapse.root.SetMargin(inkMargin(SSFGroupButton.PairGap(), 0.0, 0.0, 0.0));
      first = false;
    }
    if IsDefined(this.m_count) && !this.m_countLeft {
      this.m_count.SetMargin(inkMargin(first ? 0.0 : this.m_gap, 0.0, 0.0, 0.0));
    }
  }

  // The left-most field (search box, else the sort button, else Filters,
  // else the count): where the backpack's edge gap is measured.
  private func FirstField() -> wref<inkWidget> {
    if IsDefined(this.m_input) {
      return this.m_input.GetRootWidget();
    }
    if IsDefined(this.m_sort) {
      return this.m_sort;
    }
    if IsDefined(this.m_ownSort) {
      return this.m_ownSort;
    }
    if IsDefined(this.m_filterButton) {
      return this.m_filterButton;
    }
    return this.m_count;
  }

  // The toolbar has something besides the count: the search box, a sort
  // button (SSF's own, or the game's that the adapter moves in after Attach;
  // every list but journal, database and shards) or the Filters button.
  public func HasFields() -> Bool {
    return this.m_showSearch || this.m_showFilters || this.m_pane.OwnSort() || !this.m_pane.SearchOnly();
  }

  public func HasSearch() -> Bool {
    return IsDefined(this.m_input);
  }

  public func RestoreSort() {
    let button: wref<inkWidget> = this.m_sort;
    let parent: wref<inkCompoundWidget> = this.m_sortParent;
    this.m_sort = null;
    if !IsDefined(button) {
      return;
    }
    let panel: wref<inkWidget> = this.m_panel;
    if IsDefined(panel) && button.GetParentWidget() != panel {
      // another mod took the button somewhere else: it stays there
      return;
    }
    if !IsDefined(parent) {
      // its old place is gone: next to the toolbar, or it would go with it
      parent = IsDefined(panel) ? panel.GetParentWidget() as inkCompoundWidget : null;
      if !IsDefined(parent) {
        this.m_sort = button;
        return;
      }
      button.Reparent(parent, SSFLayout.ChildIndex(parent, panel));
      button.SetMargin(inkMargin(0.0, 0.0, 0.0, 0.0));
      button.SetVisible(true);
      return;
    }
    button.Reparent(parent, -1);
    if this.m_sortIndex >= 0 {
      parent.ReorderChild(button, this.m_sortIndex);
    }
    button.SetMargin(this.m_sortMargin);
    button.SetHAlign(this.m_sortHAlign);
    button.SetVAlign(this.m_sortVAlign);
    button.SetVisible(this.m_sortVisible);
  }

  public func GetSortButton() -> wref<inkWidget> {
    return this.m_sort;
  }

  // The search box shrinks (not below MinBoxWidth) so that the whole toolbar
  // fits maxWidth.
  private func FitWidth(maxWidth: Float) {
    if maxWidth <= 0.0 || !IsDefined(this.m_input) {
      return;
    }
    if this.InAccordion() {
      // the box alone, as wide as its place
      this.m_input.SetWidth(maxWidth);
      return;
    }
    let others: Float = SSFToolbar.CountReserve() + this.m_gap;
    if IsDefined(this.m_sort) {
      others += this.m_sort.GetWidth() + this.m_gap;
    }
    if IsDefined(this.m_ownSort) {
      others += SSFToolbar.OwnSortWidth() + this.m_gap;
    }
    if this.m_showFilters {
      others += SSFToolbar.FilterWidth() + this.m_gap;
    }
    if this.m_showGroups {
      others += SSFGroupButton.PairWidth() + this.m_gap;
    }
    let wanted: Float = Cast<Float>(SSFService.Get().GetSettings().boxWidth);
    let room: Float = MaxF(SSFToolbar.MinBoxWidth(), maxWidth - others);
    // the journal's measured overlay (0.4.6): the box fills the room, so it
    // starts right after the tab row's gap
    this.m_input.SetWidth(IsDefined(this.m_fitRow) && this.m_fitted ? room : MinF(wanted, room));
  }

  // ------------------------------------------------------------ attach / detach

  // Joins the vanilla layout as the placement says (see SSFPlace).
  public func Attach(place: ref<SSFPlacement>) -> Bool {
    if !IsDefined(place) || !IsDefined(place.parent) || !IsDefined(this.m_owner) {
      SSFLog("no place for the toolbar of the " + SSFPanes.Label(this.m_pane.id) + " list");
      return false;
    }
    if !this.HasFields() {
      // issue #108: the search box is off on a list that has nothing else
      SSFDebug("search box off: no toolbar on the " + SSFPanes.Label(this.m_pane.id) + " list");
      return false;
    }
    let parent: wref<inkCompoundWidget> = place.parent;
    let s: ref<SSFSettings> = SSFService.Get().GetSettings();
    this.Reparent(parent, this.m_owner);
    let panel: ref<inkHorizontalPanel> = this.m_panel;
    let x: Float = Cast<Float>(s.offsetX);
    let y: Float = Cast<Float>(s.offsetY);
    this.m_offsetX = x;
    this.m_offsetY = y;
    panel.SetHAlign(inkEHorizontalAlign.Left);
    switch place.mode {
      case SSFPlace.Append:
        panel.SetMargin(SSFToolbar.OffsetMargin(inkMargin(SSFToolbar.Gap(), place.topMargin, 0.0, 0.0), x, y));
        if y != 0.0 {
          // the toolbar is the row's highest part, so top and centre are the
          // same place; from the top the margin counts exactly once
          panel.SetVAlign(inkEVerticalAlign.Top);
        }
        if IsDefined(place.gridRow) {
          this.m_edgeGrid = place.gridRow;
          this.m_edgeWidth = place.rowWidth > 0.0 ? place.rowWidth : SSFToolbar.BackpackRowWidth();
          this.m_edgeList = place.rowList;
          this.SetFieldGap(SSFToolbar.IconGap());
        }
        break;
      case SSFPlace.Insert:
        panel.SetMargin(SSFToolbar.OffsetMargin(inkMargin(0.0, place.topMargin, 0.0, place.bottomMargin), x, y));
        if place.index >= 0 {
          parent.ReorderChild(panel, place.index);
        }
        break;
      case SSFPlace.Overlay:
        panel.SetHAlign(inkEHorizontalAlign.Right);
        panel.SetMargin(SSFToolbar.OffsetMargin(SSFToolbar.OverlayMargin(place.rowHeight, place.rightMargin), x, y));
        if place.index >= 0 {
          parent.ReorderChild(panel, place.index);
        }
        if place.countLeft && IsDefined(this.m_count) {
          this.m_count.Reparent(panel, 0);
          this.m_count.SetMargin(inkMargin(0.0, 0.0, SSFToolbar.Gap(), 0.0));
          this.m_countLeft = true;
          this.SpaceFields();
        }
        this.m_overlayRow = place.rowHeight;
        this.m_overlayRight = place.rightMargin;
        this.m_fitRow = place.fitRow;
        this.m_fitButtons = place.fitButtons;
        this.m_fitScale = place.fitScale;
        this.m_fitHolder = parent;
        break;
      case SSFPlace.CanvasTop:
        panel.SetAnchor(inkEAnchor.TopLeft);
        panel.SetAnchorPoint(Vector2(0.0, 0.0));
        panel.SetMargin(SSFToolbar.OffsetCanvasMargin(inkMargin(place.leftMargin, place.topMargin, 0.0, 0.0), x, y, false));
        if place.boxHeight > 0.0 && IsDefined(this.m_input) {
          panel.SetVAlign(inkEVerticalAlign.Top);
          this.m_input.SSFSetHeight(place.boxHeight);
        }
        break;
      default:
        if parent.IsA(n"inkCanvas") {
          panel.SetAnchor(inkEAnchor.CenterRight);
          panel.SetAnchorPoint(Vector2(1.0, 0.5));
          panel.SetMargin(SSFToolbar.OffsetCanvasMargin(inkMargin(0.0, 0.0, place.rightMargin, 0.0), x, y, true));
        } else {
          panel.SetMargin(SSFToolbar.OffsetMargin(inkMargin(0.0, 0.0, 0.0, 0.0), x, y));
        }
    }
    this.MoveVanilla(place);
    if IsDefined(place.watchTop) {
      this.m_watched = true;
      this.m_watchColumn = parent;
      this.m_watchHolder = place.watchHolder;
      this.m_watchTop = place.watchTop;
    }
    this.m_maxWidth = place.maxWidth;
    this.FitWidth(place.maxWidth);
    this.m_flyoutHost = place.flyoutHost;
    let owner: ref<inkGameController> = this.m_owner;
    owner.RegisterToGlobalInputCallback(n"OnPostOnPress", this, n"OnGlobalPress");
    owner.RegisterToGlobalInputCallback(n"OnPostOnRelease", this, n"OnGlobalRelease");
    if this.InAccordion() {
      owner.RegisterToGlobalInputCallback(n"OnPreOnRelease", this, n"OnAccordionPreRelease");
    }
    // 0.4.6 (issue #42): the raw key event sees Ctrl and the focus key
    // whatever widget has the focus or the hover
    let cs: ref<CallbackSystem> = GameInstance.GetCallbackSystem();
    if IsDefined(cs) {
      cs.RegisterCallback(n"Input/Key", this, n"OnRawKey");
      this.m_keyHook = true;
    }
    this.m_attached = true;
    SSFService.Get().Register(this);
    this.m_pane.countDirty = true;
    this.ScheduleCount();
    return true;
  }

  // Pushes and shrinks the vanilla widgets the placement names (bounded by
  // SSFPlacement.MaxWidgets) and keeps their old values for RestoreVanilla.
  private func MoveVanilla(place: ref<SSFPlacement>) {
    let n: Int32 = Min(Min(ArraySize(place.push), ArraySize(place.pushTop)), SSFPlacement.MaxWidgets());
    let i: Int32 = 0;
    while i < n {
      let w: wref<inkWidget> = place.push[i];
      if IsDefined(w) {
        let m: inkMargin = w.GetMargin();
        ArrayPush(this.m_push, w);
        ArrayPush(this.m_pushMargin, m);
        w.SetMargin(inkMargin(m.left, place.pushTop[i], m.right, m.bottom));
      }
      i += 1;
    }
    n = Min(ArraySize(place.hide), SSFPlacement.MaxWidgets());
    i = 0;
    while i < n {
      let w: wref<inkWidget> = place.hide[i];
      if IsDefined(w) {
        ArrayPush(this.m_hide, w);
        ArrayPush(this.m_hideVisible, w.IsVisible());
        ArrayPush(this.m_hideAffects, w.GetAffectsLayoutWhenHidden());
        // a hidden widget with the flag off leaves the layout (the header
        // Flex would shift): keep its space
        w.SetAffectsLayoutWhenHidden(true);
        w.SetVisible(false);
      }
      i += 1;
    }
    if place.shrinkBy <= 0.0 {
      return;
    }
    n = Min(ArraySize(place.shrink), SSFPlacement.MaxWidgets());
    i = 0;
    while i < n {
      let w: wref<inkWidget> = place.shrink[i];
      if IsDefined(w) {
        let h: Float = w.GetHeight();
        ArrayPush(this.m_shrink, w);
        ArrayPush(this.m_shrinkHeight, h);
        w.SetHeight(SSFRowMath.Shrunk(h, place.shrinkBy));
      }
      i += 1;
    }
  }

  // Gives the vanilla widgets their margins and heights back (the menu stays
  // open and the toolbar goes).
  private func RestoreVanilla() {
    let n: Int32 = Min(ArraySize(this.m_push), ArraySize(this.m_pushMargin));
    let i: Int32 = 0;
    while i < n {
      let w: wref<inkWidget> = this.m_push[i];
      if IsDefined(w) {
        w.SetMargin(this.m_pushMargin[i]);
      }
      i += 1;
    }
    n = Min(ArraySize(this.m_shrink), ArraySize(this.m_shrinkHeight));
    i = 0;
    while i < n {
      let w: wref<inkWidget> = this.m_shrink[i];
      if IsDefined(w) {
        w.SetHeight(this.m_shrinkHeight[i]);
      }
      i += 1;
    }
    n = Min(Min(ArraySize(this.m_hide), ArraySize(this.m_hideVisible)), ArraySize(this.m_hideAffects));
    i = 0;
    while i < n {
      let w: wref<inkWidget> = this.m_hide[i];
      if IsDefined(w) {
        w.SetVisible(this.m_hideVisible[i]);
        w.SetAffectsLayoutWhenHidden(this.m_hideAffects[i]);
      }
      i += 1;
    }
    ArrayClear(this.m_hide);
    ArrayClear(this.m_hideVisible);
    ArrayClear(this.m_hideAffects);
    ArrayClear(this.m_push);
    ArrayClear(this.m_pushMargin);
    ArrayClear(this.m_shrink);
    ArrayClear(this.m_shrinkHeight);
  }

  public func Detach(removeWidget: Bool) {
    if !this.m_attached {
      return;
    }
    this.m_attached = false;
    if removeWidget {
      this.CloseFlyout();
    } else {
      // the menu is closing: drop the panel without touching its widgets
      this.m_flyout = null;
      SSFService.Get().SetFlyout(this, false);
    }
    if IsDefined(this.m_tip) {
      this.m_tip.Close(removeWidget);
      this.m_tip = null;
    }
    if IsDefined(this.m_input) && this.m_input.IsFocused() {
      GameInstance.GetInkSystem().ResetFocus();
    }
    if this.InAccordion() {
      if removeWidget {
        this.m_pane.SetSearch("");
        this.ResumeListKeys();
      }
      // a closing menu drops its callbacks itself; never add them back there
      this.m_keysPaused = false;
      this.StopTimer(this.m_keysProxy, n"OnListKeysTimer");
      if IsDefined(this.m_owner) {
        this.m_owner.UnregisterFromGlobalInputCallback(n"OnPreOnRelease", this, n"OnAccordionPreRelease");
      }
    }
    this.StopTimer(this.m_debounceProxy, n"OnDebounceDone");
    this.StopTimer(this.m_countProxy, n"OnCountDone");
    this.StopTimer(this.m_escapeProxy, n"OnEscapeDone");
    this.StopTimer(this.m_focusProxy, n"OnFocusCheck");
    this.StopTimer(this.m_refilterProxy, n"OnRefilterDone");
    this.m_refilterPending = false;
    this.m_focusPending = false;
    let owner: ref<inkGameController> = this.m_owner;
    if IsDefined(owner) {
      owner.UnregisterFromGlobalInputCallback(n"OnPostOnPress", this, n"OnGlobalPress");
      owner.UnregisterFromGlobalInputCallback(n"OnPostOnRelease", this, n"OnGlobalRelease");
    }
    if this.m_keyHook {
      let cs: ref<CallbackSystem> = GameInstance.GetCallbackSystem();
      if IsDefined(cs) {
        cs.UnregisterCallback(n"Input/Key", this, n"OnRawKey");
      }
      this.m_keyHook = false;
    }
    this.m_pane.SetToolbar(null);
    if removeWidget {
      // The menu stays open (it rebuilds its lists): give back the vanilla
      // widgets before the toolbar goes.
      this.RestoreSort();
      this.RestoreVanilla();
      let root: wref<inkWidget> = this.GetRootWidget();
      // (a sort button without any place to go keeps its toolbar)
      if IsDefined(root) && !IsDefined(this.m_sort) {
        let parent: wref<inkCompoundWidget> = root.GetParentWidget() as inkCompoundWidget;
        if IsDefined(parent) {
          parent.RemoveChild(root);
        }
      }
    }
    SSFDebug("detached from the " + SSFPanes.Label(this.m_pane.id) + " list");
  }

  // 0.4.33 (issue #186): the toolbar still sits in the list's column with its
  // fields, the list too, and nothing between them and the tab is hidden.
  private func PlaceIntact() -> Bool {
    let panel: wref<inkWidget> = this.m_panel;
    if !IsDefined(panel) || !IsDefined(this.m_watchColumn) || !IsDefined(this.m_watchHolder) {
      return false;
    }
    if panel.GetParentWidget() != this.m_watchColumn || this.m_watchHolder.GetParentWidget() != this.m_watchColumn {
      return false;
    }
    if !IsDefined(this.m_input) && (!IsDefined(this.m_sort) || this.m_sort.GetParentWidget() != panel) {
      return false;
    }
    return SSFLayout.ShownBelow(this.m_watchColumn, this.m_watchTop);
  }

  // Called when the tab opens and on the count poll. False: the layout was
  // changed after the toolbar went in, so the toolbar is gone, the sort button
  // is back where it was, and the list has no search text of SSF any more.
  public func CheckPlace() -> Bool {
    if !this.m_attached || !this.m_watched || this.PlaceIntact() {
      return true;
    }
    SSFLog(SSFPanes.Label(this.m_pane.id) + ": the layout was changed by another mod, toolbar removed, sort button given back");
    this.m_pane.SetSearch("");
    // the service holds the last reference besides this one
    let self: ref<SSFToolbar> = this;
    self.Detach(true);
    SSFService.Get().Unregister(self);
    return false;
  }

  public func GetOwner() -> wref<inkGameController> {
    return this.m_owner;
  }

  public func IsPreferred() -> Bool {
    return this.m_preferred;
  }

  public func GetPane() -> ref<SSFPane> {
    return this.m_pane;
  }

  // Shows or hides the whole toolbar while it stays attached (cyberware: only
  // while the chooser is open). Hiding ends typing and closes the panels.
  public func SetShown(on: Bool) {
    let root: wref<inkWidget> = this.GetRootWidget();
    if IsDefined(root) {
      root.SetVisible(on);
    }
    if !on {
      this.CloseFlyout();
      this.EndTyping();
    }
  }

  public func IsAttached() -> Bool {
    return this.m_attached;
  }

  // False while the toolbar's tab or screen part is hidden (crafting tabs).
  public func IsShown() -> Bool {
    return this.m_attached && SSFLayout.IsShown(this.GetRootWidget());
  }

  // ------------------------------------------------------------ state

  public func IsTyping() -> Bool {
    return this.m_attached && IsDefined(this.m_input) && this.m_input.IsFocused();
  }

  public func IsFlyoutOpen() -> Bool {
    return IsDefined(this.m_flyout);
  }

  public func IsCapturing() -> Bool {
    return this.m_attached && (this.IsTyping() || this.IsFlyoutOpen() || this.m_escapePending || this.m_focusPending);
  }

  public func OnInputFocus(focused: Bool) {
    if focused {
      this.PauseListKeys();
    } else {
      this.ListKeysSoon();
    }
    SSFService.Get().SetTyping(this, focused);
    SSFDebug("search box " + (focused ? "focused" : "left") + " (" + SSFPanes.Label(this.m_pane.id) + ")");
  }

  // ------------------------------------------------------------ accordion list (issue #191)

  private func InAccordion() -> Bool {
    return IsDefined(this.m_pane.accordion);
  }

  // The box got the focus: the other mod's list must not react to the keys.
  private func PauseListKeys() {
    this.m_idlePolls = 0;
    this.m_enterDown = false;
    if this.m_keysPaused || !this.m_attached || !this.InAccordion() {
      return;
    }
    this.m_keysPaused = true;
    SSFAccordion.SetKeys(this.m_owner, false);
    SSFDebug("accordion list: keys off");
  }

  private func ResumeListKeys() {
    if !this.m_keysPaused {
      return;
    }
    this.m_keysPaused = false;
    this.m_enterDown = false;
    SSFAccordion.SetKeys(this.m_owner, true);
    SSFDebug("accordion list: keys on");
  }

  // Enter leaves the box on its press; its release belongs to the box too.
  public func NoteEnter() {
    this.ForgetMouse();
    if this.m_keysPaused {
      this.m_enterDown = true;
    }
  }

  // A key went down: the next click is not the mouse's until it is pressed again.
  public func ForgetMouse() {
    this.m_mouseStroke = false;
  }

  // The box was left: the keys go back to the list outside of the running
  // input event, and soon, because the game's own cursor moves on the arrow
  // keys whether the list hears them or not.
  private func ListKeysSoon() {
    if !this.m_keysPaused || this.m_enterDown || !this.m_attached {
      return;
    }
    this.StopTimer(this.m_keysProxy, n"OnListKeysTimer");
    this.m_keysProxy = this.StartTimer(this.m_keysTimer, SSFAccordion.KeysDelay(), n"OnListKeysTimer");
  }

  protected cb func OnListKeysTimer(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_keysProxy = null;
    if this.m_attached && !this.m_enterDown && !this.IsCapturing() {
      this.ResumeListKeys();
    }
    return true;
  }

  // Safety net on the count poll: no timer, or Enter's release was not seen.
  private func PollListKeys() {
    if !this.m_keysPaused {
      return;
    }
    if this.IsCapturing() {
      this.m_idlePolls = 0;
      return;
    }
    this.m_idlePolls += 1;
    if this.m_idlePolls >= (this.m_enterDown ? SSFAccordion.HeldPolls() : SSFAccordion.IdlePolls()) {
      this.ResumeListKeys();
    }
  }

  // Before any widget gets the release. F, Enter and pad A are bound to the
  // menu's click, and the list's rows take every click: the F of Ctrl+F opened
  // the quest under the mouse. Such a click is dropped from the focus key's
  // press on, while the box is in use and until its keys are up. The left
  // mouse button is never blocked. The game sends one event per action, so a
  // mouse click does not answer mouse_left: its press is noted instead.
  protected cb func OnAccordionPreRelease(evt: ref<inkPointerEvent>) -> Bool {
    if !this.m_attached {
      return false;
    }
    let left: Bool = evt.IsAction(n"mouse_left");
    if !evt.IsAction(n"click") {
      if left {
        // the click event of the same release may still follow
        this.m_mouseUpAt = SSFNow();
      }
      return false;
    }
    let stroke: Bool = SSFAccordion.MouseStroke(this.m_mouseStroke, this.m_mouseUpAt, SSFNow());
    this.m_mouseStroke = false;
    let inUse: Bool = this.m_keysPaused || this.IsCapturing();
    // Ctrl + F of which only the release arrives: its click comes first
    let s: ref<SSFSettings> = SSFService.Get().GetSettings();
    let focusKey: Bool = this.HasSearch() && s.focusNeedsCtrl && evt.IsControlDown() && Equals(s.ssfFocusKey, EInputKey.IK_F);
    if !SSFAccordion.BlocksClick(left || stroke, inUse, focusKey) {
      if inUse {
        SSFDebug("accordion list: click passed, box in use (" + (left ? "mouse_left" : "left button pressed before") + ")");
      }
      return false;
    }
    SSFDebug("accordion list: click of a key blocked" + (this.m_focusPending ? " (focus key window)" : ""));
    // the event may end here: what SSF needs from it is noted now
    if this.m_focusPending || focusKey {
      this.OnFocusKeyReleased("pre", evt.IsControlDown());
    }
    if IsDefined(this.m_input) {
      this.m_input.SSFReleaseClickKey();
    }
    if this.m_enterDown {
      this.m_enterDown = false;
      this.ListKeysSoon();
    }
    evt.Handle();
    evt.Consume();
    return true;
  }

  // The other mod adds its widgets after SSF's: the toolbar goes above them,
  // so that it gets the clicks wherever the offset puts it. Bounded, and not
  // while the box is in use.
  private func RaiseOverAccordion() {
    let panel: ref<inkHorizontalPanel> = this.m_panel;
    if !this.InAccordion() || !IsDefined(panel) || this.m_raises >= 8 || this.m_keysPaused || this.IsCapturing() {
      return;
    }
    let root: wref<inkCompoundWidget> = panel.GetParentWidget() as inkCompoundWidget;
    let own: Int32 = SSFLayout.ChildIndex(root, panel);
    if own < 0 || own > SSFAccordion.TopIndex(root) {
      return;
    }
    this.m_raises += 1;
    root.ReorderChild(panel, root.GetNumChildren() - 1);
    this.RestartTimers();
    SSFDebug("accordion list: toolbar moved from child " + IntToString(own) + " to " + IntToString(SSFLayout.ChildIndex(root, panel)));
  }

  public func OnHovered() {
    SSFService.Get().SetTarget(this);
  }

  // One press must be enough (0.4.2): the vanilla list or the key's own
  // release can take the focus back, so the focus is checked on every tick
  // of the focus key window (SSFFocusWindow, 0.4.6) and requested again
  // while it is not in. The window stays open until shortly after the key's
  // release (seen in the raw key event or the menu's release callback), so
  // the guard blocks the key's vanilla action on the press and the release.
  public func Focus() {
    if !IsDefined(this.m_input) {
      return;
    }
    this.CloseFlyout();
    this.ForgetMouse();
    this.m_focusPending = true;
    this.m_focusKeyReleased = false;
    this.m_focusAfterRelease = 0;
    this.m_focusTicks = 0;
    this.m_input.RequestSetFocus();
    this.StopTimer(this.m_focusProxy, n"OnFocusCheck");
    this.m_focusProxy = this.StartTimer(this.m_focusTimer, SSFFocusWindow.Tick(), n"OnFocusCheck");
  }

  protected cb func OnFocusCheck(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_focusProxy = null;
    if !this.m_attached || !IsDefined(this.m_input) || !this.m_focusPending {
      this.m_focusPending = false;
      return true;
    }
    this.m_focusTicks += 1;
    if this.m_focusKeyReleased {
      this.m_focusAfterRelease += 1;
    }
    let focused: Bool = this.m_input.IsFocused();
    if !focused {
      this.m_input.RequestSetFocus();
    }
    if SSFFocusWindow.Done(this.m_focusKeyReleased, this.m_focusAfterRelease, this.m_focusTicks, focused) {
      this.m_focusPending = false;
      SSFDebug("focus key: window closed after " + IntToString(this.m_focusTicks) + " ticks"
        + (this.m_focusKeyReleased ? "" : ", no release seen") + (focused ? "" : ", box not focused"));
      return true;
    }
    this.m_focusProxy = this.StartTimer(this.m_focusTimer, SSFFocusWindow.Tick(), n"OnFocusCheck");
    return true;
  }

  // The focus key's release (raw key event or the menu's release callback).
  // 0.4.9 (issue #42): a release that counts with no window open (its press
  // was not seen) sets the latch and opens the window too.
  private func OnFocusKeyReleased(source: String, eventCtrl: Bool) {
    if !IsDefined(this.m_input) {
      return;
    }
    let svc: ref<SSFService> = SSFService.Get();
    if !this.m_focusPending && svc.GetTarget(this.m_owner) != this {
      return;
    }
    let armed: Bool = svc.FocusArmed(eventCtrl);
    svc.TraceFocusKey(source + " release, ctrl event " + BoolToString(eventCtrl) + " / held " + BoolToString(svc.IsCtrlDown())
      + (this.m_focusPending ? ": window sees the release" : (armed ? ": no window open, opening it" : ": not armed")));
    if this.m_focusPending {
      this.m_focusKeyReleased = true;
    }
    if armed {
      svc.NoteFocusKey(source + " release", true);
    }
  }

  // The service saw the focus key's release in a guard hook (0.4.9).
  public func OnFocusKeyReleaseSeen() {
    if this.m_focusPending {
      this.m_focusKeyReleased = true;
    }
  }

  // The focus key seen by a guard hook or a release with no window open
  // (0.4.9, issue #42): called shortly after from SSFFocusOpenCallback.
  // released: the key is already up, so the window closes shortly after.
  public func FocusFromKey(where: String, released: Bool) {
    if !this.m_attached || !IsDefined(this.m_input) || this.IsTyping() {
      return;
    }
    if this.m_focusPending {
      if released {
        this.m_focusKeyReleased = true;
      }
      return;
    }
    SSFDebug("focus key: window opened from " + where + (released ? " (key already released)" : ""));
    this.Focus();
    if released {
      this.m_focusKeyReleased = true;
    }
  }

  // A press of the focus key (raw key event or the menu's press callback):
  // opens the focus key window when it counts. Only reads state and starts
  // the window (RequestSetFocus + an ink timer).
  // No search box on this list (issue #108): the key is not SSF's here.
  private func OnFocusKeyPressed(source: String, eventCtrl: Bool) {
    if !IsDefined(this.m_input) {
      return;
    }
    this.ForgetMouse();
    let svc: ref<SSFService> = SSFService.Get();
    if svc.GetTarget(this.m_owner) != this {
      return;
    }
    let decision: String;
    if this.IsTyping() {
      decision = "box already focused";
    } else {
      if this.m_focusPending {
        decision = "window already open";
      } else {
        if svc.FocusArmed(eventCtrl) {
          decision = "focus";
        } else {
          decision = "not armed";
        }
      }
    }
    svc.TraceFocusKey(source + " press, ctrl event " + BoolToString(eventCtrl) + " / held " + BoolToString(svc.IsCtrlDown())
      + ": " + decision);
    if Equals(decision, "focus") {
      this.Focus();
    }
    // 0.4.9: the latch covers the queued item events of this press
    if Equals(decision, "focus") || Equals(decision, "window already open") {
      svc.NoteFocusKey(source + " press", false);
    }
  }

  public func EndTyping() {
    this.m_focusPending = false;
    this.StopTimer(this.m_focusProxy, n"OnFocusCheck");
    if IsDefined(this.m_input) && this.m_input.IsFocused() {
      GameInstance.GetInkSystem().ResetFocus();
    }
  }

  // A mouse click while typing or with the flyout open: leave the box or
  // close the flyout unless the click is on them.
  public func OnOutsideClick() {
    if this.IsTyping() && !this.m_input.IsHovered() {
      this.EndTyping();
    }
    if IsDefined(this.m_flyout) && !this.m_filterHovered && !this.m_ownSortHovered && !this.m_flyout.IsHovered() {
      this.CloseFlyout();
    }
  }

  // Esc (or another "back") while capturing. Deferred, so every vanilla
  // handler of the same key event still sees SSF capturing and stays quiet.
  public func RequestEscape() {
    if this.m_escapePending {
      return;
    }
    this.m_escapePending = true;
    this.m_escapeProxy = this.StartTimer(this.m_escapeTimer, 0.1, n"OnEscapeDone");
  }

  protected cb func OnEscapeDone(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_escapePending = false;
    if !this.m_attached {
      return true;
    }
    if IsDefined(this.m_flyout) {
      this.CloseFlyout();
      return true;
    }
    this.StopTimer(this.m_debounceProxy, n"OnDebounceDone");
    this.m_applyingSearch = true;
    if IsDefined(this.m_input) && StrLen(this.m_input.GetText()) > 0 {
      this.m_input.SetText("");
    }
    this.m_pane.SetSearch("");
    this.m_applyingSearch = false;
    this.UpdateGroupButtons();
    this.EndTyping();
    return true;
  }

  // ------------------------------------------------------------ search

  protected cb func OnSearchInput(widget: wref<inkWidget>) -> Bool {
    if !this.m_attached {
      return true;
    }
    let delay: Int32 = SSFService.Get().GetSettings().searchDelayMs;
    this.StopTimer(this.m_debounceProxy, n"OnDebounceDone");
    if delay <= 0 {
      this.ApplySearch();
    } else {
      this.m_debounceProxy = this.StartTimer(this.m_debounceTimer, Cast<Float>(delay) / 1000.0, n"OnDebounceDone");
    }
    return true;
  }

  protected cb func OnDebounceDone(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_debounceProxy = null;
    if this.m_attached {
      this.ApplySearch();
    }
    return true;
  }

  // Not nested: SetText on the box raises OnInput, which must not filter again.
  private func ApplySearch() {
    if !IsDefined(this.m_input) || this.m_applyingSearch {
      return;
    }
    this.m_applyingSearch = true;
    this.m_pane.SetSearch(this.m_input.GetText());
    this.m_applyingSearch = false;
    this.UpdateGroupButtons();
  }

  // ------------------------------------------------------------ expand / collapse all (issue #189)

  // A search shows every match whatever the groups' state: greyed out.
  private func UpdateGroupButtons() {
    if IsDefined(this.m_expand) && IsDefined(this.m_collapse) {
      let on: Bool = !this.m_pane.query.HasSearch();
      this.m_expand.SetEnabled(on);
      this.m_collapse.SetEnabled(on);
    }
  }

  // A click on one of the two buttons: the groups, then the headers' arrows.
  public func OnGroupButton(expand: Bool) {
    if !this.m_attached || !this.m_pane.SetAllGroups(expand) {
      return;
    }
    this.PlaySound(n"Button", n"OnPress");
    let codex: ref<CodexGameController> = this.m_owner as CodexGameController;
    if IsDefined(codex) {
      codex.SSFSyncGroups();
    }
    let shards: ref<ShardsMenuGameController> = this.m_owner as ShardsMenuGameController;
    if IsDefined(shards) {
      shards.SSFSyncGroups();
    }
  }

  public func ShowTip(button: wref<inkWidget>, text: String) {
    if !this.m_attached {
      return;
    }
    if !IsDefined(this.m_tip) {
      this.m_tip = SSFButtonTip.Make(this.m_owner, this.m_flyoutHost);
    }
    this.m_tip.Show(button, text, this.InverseUIScale());
  }

  public func HideTip() {
    if IsDefined(this.m_tip) {
      this.m_tip.Hide();
    }
  }

  // ------------------------------------------------------------ refilter

  // 0.4.10 (issue #71): the backpack's pill and burger buttons share the
  // game's filter value, so the game does not filter again when one replaces
  // the other. The click hook only asks; the filter pass runs here, one ink
  // timer later, outside every vanilla handler.
  public static func RefilterDelay() -> Float = 0.05;

  public func RequestRefilter() {
    if this.m_refilterPending || !this.m_attached {
      return;
    }
    this.m_refilterPending = true;
    this.m_refilterProxy = this.StartTimer(this.m_refilterTimer, SSFToolbar.RefilterDelay(), n"OnRefilterDone");
  }

  protected cb func OnRefilterDone(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_refilterPending = false;
    this.m_refilterProxy = null;
    if !this.m_attached {
      return true;
    }
    this.m_pane.ApplyFilter();
    return true;
  }

  // ------------------------------------------------------------ count

  // The "shown / total" text is polled while the toolbar is attached: every
  // CountPoll() seconds (never 0) it is redrawn if a filter pass marked the
  // pane dirty. FilterItem itself starts no timer (issue #20). The poll stops
  // with Detach and never runs outside an open SSF menu.
  public static func CountPoll() -> Float = 0.25;

  public func ScheduleCount() {
    if this.m_countPending || !this.m_attached {
      return;
    }
    this.m_countPending = true;
    this.m_countProxy = this.StartTimer(this.m_countTimer, SSFToolbar.CountPoll(), n"OnCountDone");
  }

  protected cb func OnCountDone(proxy: ref<inkAnimProxy>) -> Bool {
    this.m_countPending = false;
    this.m_countProxy = null;
    if !this.m_attached {
      return true;
    }
    if this.m_pane.countDirty && !this.m_pane.IsBusy() {
      this.m_pane.countDirty = false;
      if IsDefined(this.m_count) {
        this.m_count.SetText(this.m_pane.CountText());
      }
    }
    if !this.CheckPlace() {
      return true;
    }
    this.RefitOverlay();
    this.RefitEdge();
    this.RaiseOverAccordion();
    this.PollListKeys();
    this.ScheduleCount();
    return true;
  }

  // Overlay (journal, 0.4.6, issue #43): measures the laid-out tab row and
  // this toolbar (arranged geometry, one scale) and narrows or widens the
  // search box so the toolbar starts the game's tab gap after the row's last
  // visible part (the [D] / pad bumper hint). Only reads widgets and sets the
  // box width when it changed; runs on the count poll, so late layout, icon
  // loads and keyboard / pad switches are followed.
  private func RefitOverlay() {
    if !IsDefined(this.m_fitRow) || !IsDefined(this.m_fitHolder) {
      return;
    }
    let scale: Float = SSFLayout.ScaleOf(this.m_fitScale);
    if scale <= 0.0 {
      return;
    }
    let found: Bool;
    let own: Vector2 = SSFLayout.Span(this.GetRootWidget(), this.m_fitHolder, scale, found);
    if !found {
      return;
    }
    let tabsRight: Float = SSFJournalTabsRight(this.m_fitRow, this.m_fitHolder, scale);
    let gap: Float = SSFJournalTabGap(this.m_fitButtons, this.m_fitHolder, scale);
    // 0.4.8 (issue #43, owner's mockup): the width as in 0.4.6 / 0.4.7 (the
    // box starts the tab gap after the row), measured from the toolbar's
    // unshifted right end; then the whole toolbar moves right so the gap
    // after the [D] hint is about one type button wide, and the box gets the
    // buttons' top and height. All three are margins and sizes (layout), so
    // the next poll measures the result and changes nothing more.
    // 0.4.31 (issue #183): the toolbar offset is taken off both measures, so
    // it moves the finished toolbar and changes neither width nor alignment.
    let ownRight: Float = own.Y - this.m_offsetX;
    let width: Float = SSFToolbar.OverlayFitWidth(ownRight - this.m_fitShift, tabsRight, gap, -1.0);
    if width < 0.0 {
      return;
    }
    let bw: Float;
    let btop: Float;
    let bh: Float;
    let buttonFound: Bool = SSFJournalButtonBox(this.m_fitButtons, this.m_fitHolder, scale, bw, btop, bh);
    let shift: Float = SSFToolbar.OverlayShift(buttonFound ? bw : 0.0, SSFToolbar.TabGap(gap));
    let height: Float = SSFToolbar.OverlayBoxHeight(buttonFound ? bh : 0.0);
    let dy: Float = this.m_fitDy;
    if buttonFound && IsDefined(this.m_input) && AbsF(height - this.m_fitHeight) <= 1.0 {
      let boxFound: Bool;
      let box: Vector2 = SSFLayout.SpanY(this.m_input.GetRootWidget(), this.m_fitHolder, scale, boxFound);
      if boxFound {
        dy = SSFToolbar.OverlayDy(this.m_fitDy, btop, box.X - this.m_offsetY);
      }
    }
    let changed: Bool = !this.m_fitted || AbsF(width - this.m_maxWidth) > 1.0 || AbsF(shift - this.m_fitShift) > 1.0
      || AbsF(height - this.m_fitHeight) > 1.0 || AbsF(dy - this.m_fitDy) > 0.5;
    if !changed {
      return;
    }
    SSFDebug("journal toolbar refit: tabs end " + FloatToString(tabsRight) + ", gap " + FloatToString(SSFToolbar.TabGap(gap))
      + ", toolbar " + FloatToString(own.X) + " - " + FloatToString(own.Y) + ", width " + FloatToString(width)
      + ", button " + (buttonFound ? FloatToString(bw) + " x " + FloatToString(bh) + " at top " + FloatToString(btop) : "not measured")
      + ", shift " + FloatToString(shift) + ", box height " + FloatToString(height) + ", dy " + FloatToString(dy));
    this.m_maxWidth = width;
    this.m_fitted = true;
    this.m_fitShift = shift;
    this.m_fitDy = dy;
    if AbsF(height - this.m_fitHeight) > 1.0 {
      this.m_fitHeight = height;
      if IsDefined(this.m_input) {
        this.m_input.SSFSetHeight(height);
      }
    }
    this.FitWidth(width);
    let panel: ref<inkHorizontalPanel> = this.m_panel;
    if IsDefined(panel) {
      let margin: inkMargin = SSFToolbar.OverlayMarginAt(this.m_overlayRow, this.m_overlayRight - shift, height, dy);
      panel.SetMargin(SSFToolbar.OffsetMargin(margin, this.m_offsetX, this.m_offsetY));
    }
  }

  // Edge (backpack, 0.4.32, issue #183). The category row is as wide as the
  // menu's header (2720 units at every resolution). In it the button grid has
  // the size rule Stretch and the toolbar a fixed size, so the toolbar always
  // ends at the header's right end and the grid gets what is left: with many
  // buttons they run on under the toolbar, and no left margin moves it. So the
  // room is computed from the number of buttons: the search box gets narrower,
  // and when even the narrowest toolbar has no room, the toolbar moves to a row
  // of its own under the buttons. It stays there until the backpack is opened
  // again, so the list does not jump while items come and go.
  public func FitButtons(count: Int32) {
    if !this.m_attached || !IsDefined(this.m_edgeGrid) || count <= 0 {
      return;
    }
    if this.m_ownRow {
      this.m_edgeButtons = count;
      return;
    }
    let room: Float = SSFToolbar.RowRoom(this.m_edgeWidth, count, SSFToolbar.IconButtonWidth() + this.m_gap);
    let needs: Float = SSFToolbar.RowNeeds(IsDefined(this.m_input), IsDefined(this.m_sort) ? this.m_sort.GetWidth() : 0.0,
      this.m_showFilters, this.m_gap);
    let what: String = IntToString(count) + " filter buttons, row " + FloatToString(this.m_edgeWidth) + ", room " + FloatToString(room)
      + ", needed " + FloatToString(needs);
    if room < needs {
      if this.IsCapturing() {
        // not under the player's hands; the count poll tries again
        this.EdgeNote(1, "waits, the search box or a panel is in use: " + what);
        return;
      }
      if this.MoveToOwnRow(what) {
        this.m_edgeButtons = count;
        return;
      }
    }
    if count != this.m_edgeButtons {
      SSFDebug("toolbar edge: " + what);
    }
    this.m_edgeButtons = count;
    this.m_maxWidth = room;
    this.FitWidth(room);
  }

  // From the category row to the row under it; the item list goes down a bit
  // (RestoreVanilla puts it back).
  private func MoveToOwnRow(why: String) -> Bool {
    let panel: ref<inkHorizontalPanel> = this.m_panel;
    if !IsDefined(panel) || this.m_ownRow {
      return false;
    }
    let row: wref<inkWidget> = panel.GetParentWidget();
    let column: wref<inkVerticalPanel>;
    if IsDefined(row) {
      column = row.GetParentWidget() as inkVerticalPanel;
    }
    let at: Int32 = SSFLayout.ChildIndex(column, row);
    if at < 0 {
      this.EdgeNote(2, "no room and no place for an own row (layout not recognised): " + why);
      return false;
    }
    this.m_ownRow = true;
    panel.Reparent(column, at + 1);
    panel.SetHAlign(inkEHorizontalAlign.Left);
    panel.SetVAlign(inkEVerticalAlign.Top);
    let list: wref<inkWidget> = this.m_edgeList;
    panel.SetMargin(SSFToolbar.OffsetMargin(inkMargin(0.0, SSFToolbar.OwnRowTop(IsDefined(list)), 0.0, 0.0), this.m_offsetX, this.m_offsetY));
    // the menu's intro may have been moving and fading the widget at the old place
    panel.SetTranslation(Vector2(0.0, 0.0));
    panel.SetOpacity(1.0);
    if IsDefined(list) {
      ArrayPush(this.m_push, list);
      ArrayPush(this.m_pushMargin, list.GetMargin());
      this.PushList(SSFToolbar.OwnRowPush());
    }
    this.m_maxWidth = this.m_edgeWidth;
    this.FitWidth(this.m_maxWidth);
    this.RestartTimers();
    SSFDebug("toolbar edge: own row under the filter buttons (" + why + (IsDefined(list) ? ")" : "), item list not found: not moved"));
    return true;
  }

  // The item list's top margin: its own (kept by MoveToOwnRow as the last
  // pushed widget) plus the push.
  private func PushList(by: Float) {
    let list: wref<inkWidget> = this.m_edgeList;
    let n: Int32 = ArraySize(this.m_pushMargin);
    if !IsDefined(list) || n == 0 {
      return;
    }
    let m: inkMargin = this.m_pushMargin[n - 1];
    this.m_edgePush = by;
    list.SetMargin(inkMargin(m.left, m.top + by, m.right, m.bottom));
  }

  // The timers are animations on the toolbar's own widgets: started again
  // after a move, in case the move ended them.
  private func RestartTimers() {
    if this.m_countPending {
      this.StopTimer(this.m_countProxy, n"OnCountDone");
      this.m_countPending = false;
      this.ScheduleCount();
    }
    if this.m_refilterPending {
      this.StopTimer(this.m_refilterProxy, n"OnRefilterDone");
      this.m_refilterPending = false;
      this.RequestRefilter();
    }
    if IsDefined(this.m_debounceProxy) {
      this.StopTimer(this.m_debounceProxy, n"OnDebounceDone");
      this.m_debounceProxy = this.StartTimer(this.m_debounceTimer, SSFToolbar.RefilterDelay(), n"OnDebounceDone");
    }
  }

  // Debug log: why the fit did something or gave up, once per kind and toolbar
  // (it runs on the count poll).
  private func EdgeNote(kind: Int32, text: String) {
    if ArrayContains(this.m_edgeNotes, kind) {
      return;
    }
    ArrayPush(this.m_edgeNotes, kind);
    SSFDebug("toolbar edge: " + text);
  }

  // The gap between Search, Sort, Filters and the count.
  private func SetFieldGap(gap: Float) {
    this.m_gap = gap;
    this.SpaceFields();
  }

  private func InverseUIScale() -> Float {
    let owner: ref<inkGameController> = this.m_owner;
    let player: ref<GameObject> = IsDefined(owner) ? owner.GetPlayerControlledObject() : null;
    if !IsDefined(player) {
      return 1.0;
    }
    let ui: ref<UISystem> = GameInstance.GetUISystem(player.GetGame());
    return IsDefined(ui) ? ui.GetInverseUIScale() : 1.0;
  }

  // Edge (backpack, 0.4.15, issue #77; 0.4.32, issue #183): checks the row on
  // the count poll. The gap between the game's filter buttons is the gap
  // between the toolbar's fields; buttons that did not come through the
  // backpack's own fill (FitButtons) are counted; and if the toolbar still
  // starts before the last button ends, it gets its own row. Reads screen
  // positions (screen pixels x inverse UI scale = layout units; black bars
  // cancel in the differences). The toolbar offset (issue #183) is left out:
  // moving the toolbar is the player's choice.
  private func RefitEdge() {
    let grid: wref<inkCompoundWidget> = this.m_edgeGrid;
    if !IsDefined(grid) {
      return;
    }
    // the box, or the first field when the box is off (issue #108)
    let field: wref<inkWidget> = this.FirstField();
    if !IsDefined(field) || !IsDefined(this.m_panel) {
      this.EdgeNote(3, "nothing to measure");
      return;
    }
    let last: wref<inkWidget>;
    let prev: wref<inkWidget>;
    let shown: Int32 = 0;
    let i: Int32 = Min(grid.GetNumChildren(), SSFLayout.MaxChildren()) - 1;
    while i >= 0 {
      let w: wref<inkWidget> = grid.GetWidgetByIndex(i);
      if IsDefined(w) && w.IsVisible() {
        shown += 1;
        if !IsDefined(last) {
          last = w;
        } else {
          if !IsDefined(prev) {
            prev = w;
          }
        }
      }
      i -= 1;
    }
    let inv: Float = this.InverseUIScale();
    if this.m_ownRow {
      this.RefitOwnRow(inv);
      return;
    }
    if !IsDefined(prev) {
      this.EdgeNote(4, "not checked yet, filter buttons: " + IntToString(shown));
      return;
    }
    let lastPos: Vector2 = WidgetUtils.LocalToGlobal(last);
    let prevPos: Vector2 = WidgetUtils.LocalToGlobal(prev);
    let boxPos: Vector2 = WidgetUtils.LocalToGlobal(field);
    let lastX: Float = lastPos.X;
    let prevX: Float = prevPos.X;
    let boxX: Float = boxPos.X;
    let measured: String = IntToString(shown) + " filter buttons, the last two at " + FloatToString(prevX * inv) + " and "
      + FloatToString(lastX * inv) + ", toolbar at " + FloatToString(boxX * inv) + ", offset " + FloatToString(this.m_offsetX)
      + ", inverse UI scale " + FloatToString(inv);
    if lastX <= prevX || boxX <= 0.0 {
      this.EdgeNote(5, "measure not usable: " + measured);
      return;
    }
    let gap: Float = SSFToolbar.IconGapOf((lastX - prevX) * inv);
    if AbsF(gap - this.m_gap) > 0.5 {
      this.SetFieldGap(gap);
      this.FitButtons(Max(shown, this.m_edgeButtons));
      return;
    }
    if shown > this.m_edgeButtons {
      this.FitButtons(shown);
      return;
    }
    let distance: Float = (boxX - lastX) * inv - this.m_offsetX;
    if !SSFToolbar.Overlaps(distance) {
      this.EdgeNote(6, "fits: " + measured);
      return;
    }
    if this.IsCapturing() {
      this.EdgeNote(7, "overlaps, waits until the search box or panel is left: " + measured);
      return;
    }
    if !this.MoveToOwnRow("overlap measured: " + measured) {
      this.EdgeNote(8, "overlaps: " + measured);
    }
  }

  // distance: the last game button's left edge to the toolbar's left edge.
  public static func Overlaps(distance: Float) -> Bool {
    return distance < SSFToolbar.IconButtonWidth() - 1.0;
  }

  // The own row: the item list must start below the toolbar. The push comes
  // from the layout file; this only adds to it when the measure says so.
  private func RefitOwnRow(inv: Float) {
    let list: wref<inkWidget> = this.m_edgeList;
    if !IsDefined(list) {
      return;
    }
    let listPos: Vector2 = WidgetUtils.LocalToGlobal(list);
    let ownPos: Vector2 = WidgetUtils.LocalToGlobal(this.m_panel);
    if listPos.Y <= 0.0 || ownPos.Y <= 0.0 {
      // not laid out yet
      return;
    }
    let height: Float = IsDefined(this.m_input) ? 80.0 : SSFToolbar.RowHeight();
    let bottom: Float = ownPos.Y * inv - this.m_offsetY + height;
    let gap: Float = listPos.Y * inv - bottom;
    let push: Float = SSFToolbar.OwnRowPushFor(this.m_edgePush, gap);
    let measured: String = "toolbar ends at " + FloatToString(bottom) + ", item list starts at " + FloatToString(listPos.Y * inv);
    if AbsF(push - this.m_edgePush) <= 0.5 {
      this.EdgeNote(9, "own row: " + measured);
      return;
    }
    SSFDebug("toolbar edge: own row: " + measured + ", list moved down " + FloatToString(this.m_edgePush) + " -> " + FloatToString(push));
    this.PushList(push);
  }

  // ------------------------------------------------------------ timers

  private func StartTimer(target: wref<inkRectangle>, duration: Float, callback: CName) -> ref<inkAnimProxy> {
    if !IsDefined(target) {
      return null;
    }
    let anim: ref<inkAnimTransparency> = new inkAnimTransparency();
    anim.SetStartTransparency(0.0);
    anim.SetEndTransparency(0.0);
    anim.SetDuration(MaxF(duration, 0.001));
    let def: ref<inkAnimDef> = new inkAnimDef();
    def.AddInterpolator(anim);
    let proxy: ref<inkAnimProxy> = target.PlayAnimation(def);
    if IsDefined(proxy) {
      proxy.RegisterToCallback(inkanimEventType.OnFinish, this, callback);
    }
    return proxy;
  }

  private func StopTimer(proxy: ref<inkAnimProxy>, callback: CName) {
    if IsDefined(proxy) {
      proxy.UnregisterFromCallback(inkanimEventType.OnFinish, this, callback);
      proxy.Stop();
    }
  }

  // ------------------------------------------------------------ filters

  public func UpdateFilterLabel() {
    if !IsDefined(this.m_filterLabel) {
      return;
    }
    let n: Int32 = SSFFacet.CountBits(this.m_pane.query.facets);
    if n > 0 {
      this.m_filterLabel.SetText("Filters (" + IntToString(n) + ")");
    } else {
      this.m_filterLabel.SetText("Filters");
    }
    // Highlight (#93): the label and the frame take SSF's "on" blue (the
    // checked options of the filter screen) while any option is active.
    let lit: Bool = n > 0 && SSFService.Get().GetSettings().highlightFilters;
    this.m_filterLabel.BindProperty(n"tintColor", lit ? SSFFlyout.OnColor() : SSFFlyout.OffColor());
    this.PaintFilterFrame(lit);
  }

  // Frame: red while hovered, else blue when lit, else the idle grey.
  private func PaintFilterFrame(lit: Bool) {
    if !IsDefined(this.m_filterFrame) {
      return;
    }
    let color: CName = n"MainColors.Fullscreen_SecondaryBackground4";
    if this.m_filterHovered {
      color = n"MainColors.Red";
    } else if lit {
      color = SSFFlyout.OnColor();
    }
    this.m_filterFrame.BindProperty(n"tintColor", color);
  }

  private func FilterLit() -> Bool {
    return SSFFacet.CountBits(this.m_pane.query.facets) > 0 && SSFService.Get().GetSettings().highlightFilters;
  }

  protected cb func OnFilterButtonRelease(evt: ref<inkPointerEvent>) -> Bool {
    if evt.IsAction(n"click") {
      this.PlaySound(n"Button", n"OnPress");
      this.ToggleFlyout();
      evt.Handle();
    }
    return false;
  }

  protected cb func OnFilterButtonHoverOver(evt: ref<inkPointerEvent>) -> Bool {
    this.m_filterHovered = true;
    this.OnHovered();
    this.PaintFilterFrame(this.FilterLit());
    return false;
  }

  protected cb func OnFilterButtonHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.m_filterHovered = false;
    this.PaintFilterFrame(this.FilterLit());
    return false;
  }

  public func ToggleFlyout() {
    if IsDefined(this.m_flyout) {
      let wasSort: Bool = this.m_flyoutIsSort;
      this.CloseFlyout();
      if wasSort {
        this.OpenFlyout();
      }
    } else {
      this.OpenFlyout();
    }
  }

  public func ToggleSortList() {
    if IsDefined(this.m_flyout) {
      let wasSort: Bool = this.m_flyoutIsSort;
      this.CloseFlyout();
      if !wasSort {
        this.OpenSortList();
      }
    } else {
      this.OpenSortList();
    }
  }

  // SSF's sort list, directly under its button (above it near the screen
  // bottom), at least as wide as the button. Centred on the menu if the
  // button position is not known yet.
  public func OpenSortList() {
    let button: wref<inkCanvas> = this.m_ownSort;
    if IsDefined(this.m_flyout) || !IsDefined(this.m_flyoutHost) || !IsDefined(button) {
      return;
    }
    this.EndTyping();
    let ids: array<Int32> = SSFSortIds.PaneOrdered(this.m_pane.id);
    let found: Bool;
    let pos: Vector2 = SSFLayout.Offset(button, this.m_flyoutHost, found);
    let listH: Float = SSFDropdownMath.ListHeight(ArraySize(ids));
    let top: Float = SSFDropdownMath.ListTop(pos.Y, button.GetHeight(), listH);
    let list: ref<SSFSortList> = SSFSortList.MakeList(this, ids, pos.X, top, MaxF(button.GetWidth(), SSFSortList.MinWidth()), found);
    list.Reparent(this.m_flyoutHost, this.m_owner);
    this.m_flyout = list;
    this.m_flyoutIsSort = true;
    SSFService.Get().SetFlyout(this, true);
    SSFDebug("sort list opened (" + SSFPanes.Label(this.m_pane.id) + (found ? "" : ", position unknown: centred") + ")");
  }

  // A sort list entry was chosen (0 = the game's order).
  public func PickSort(id: Int32) {
    this.m_pane.SetSortId(id, true);
    this.m_pane.ApplySort();
    this.UpdateSortLabel();
    this.CloseFlyout();
  }

  public func OpenFlyout() {
    if IsDefined(this.m_flyout) || !IsDefined(this.m_flyoutHost) {
      return;
    }
    this.EndTyping();
    let flyout: ref<SSFFlyout> = SSFFlyout.Make(this);
    flyout.Reparent(this.m_flyoutHost, this.m_owner);
    this.m_flyout = flyout;
    this.m_flyoutIsSort = false;
    SSFService.Get().SetFlyout(this, true);
    SSFDebug("filters opened (" + SSFPanes.Label(this.m_pane.id) + ")");
  }

  public func CloseFlyout() {
    if !IsDefined(this.m_flyout) {
      return;
    }
    let root: wref<inkWidget> = this.m_flyout.GetRootWidget();
    let host: ref<inkCompoundWidget> = this.m_flyoutHost;
    if IsDefined(root) && IsDefined(host) {
      host.RemoveChild(root);
    }
    this.m_flyout = null;
    this.m_flyoutIsSort = false;
    SSFService.Get().SetFlyout(this, false);
    this.UpdateFilterLabel();
    this.UpdateSortLabel();
  }

  public func ToggleFacet(index: Int32) {
    let bit: Int32 = SSFFacet.Bit(index);
    let mask: Int32 = this.m_pane.query.facets;
    if (mask & bit) != 0 {
      mask = mask - bit;
    } else {
      mask = mask + bit;
    }
    this.m_pane.SetFacets(mask);
    this.UpdateFilterLabel();
  }

  public func ResetFacets() {
    this.m_pane.SetFacets(0);
    this.UpdateFilterLabel();
  }

  // ------------------------------------------------------------ global input

  protected cb func OnGlobalPress(evt: ref<inkPointerEvent>) -> Bool {
    if !this.m_attached {
      return false;
    }
    let svc: ref<SSFService> = SSFService.Get();
    // 0.4.8 (issue #42): the event's own modifier flag counts too; nothing
    // here clears Ctrl except the release of the Ctrl key (SSFCtrlTrack)
    let ctrl: Bool = evt.IsControlDown();
    svc.TrackCtrl(evt.IsAction(n"SSFModifier"), true, false, ctrl, "menu press");
    if evt.IsAction(n"SSFFocusSearch") {
      this.OnFocusKeyPressed("menu", ctrl);
    }
    if evt.IsAction(n"mouse_left") {
      this.m_mouseStroke = true;
      this.m_mouseUpAt = -1.0;
    }
    // the accordion list's rows consume the click's release (issue #191)
    if this.m_keysPaused && evt.IsAction(n"mouse_left") && this.IsTyping() && !this.m_input.IsHovered() {
      this.EndTyping();
    }
    return false;
  }

  // Codeware's raw key event (0.4.6, issue #42): every key, whatever widget
  // has the focus or the hover, so Ctrl and the focus key are seen even when
  // the menu's own callbacks route the key to the hovered item. Only sets
  // SSF state and requests the focus (input dispatch, UI thread). 0.4.8: a
  // key event whose Ctrl flag is false no longer clears the Ctrl state.
  protected cb func OnRawKey(evt: ref<KeyInputEvent>) -> Bool {
    if !this.m_attached || !IsDefined(evt) {
      return false;
    }
    let svc: ref<SSFService> = SSFService.Get();
    let key: Int32 = EnumInt(evt.GetKey());
    let act: EInputAction = evt.GetAction();
    let pressed: Bool = Equals(act, EInputAction.IACT_Press);
    let released: Bool = Equals(act, EInputAction.IACT_Release);
    if !pressed && !released {
      return false;
    }
    svc.NoteRawKey(key, act);
    let isCtrl: Bool = key == EnumInt(EInputKey.IK_LControl) || key == EnumInt(EInputKey.IK_RControl);
    svc.TrackCtrl(isCtrl, pressed, released, evt.IsControlDown(), "raw");
    if isCtrl || key != EnumInt(svc.GetSettings().ssfFocusKey) {
      return false;
    }
    if released {
      this.OnFocusKeyReleased("raw", evt.IsControlDown());
    } else {
      this.OnFocusKeyPressed("raw", evt.IsControlDown());
    }
    return false;
  }

  protected cb func OnGlobalRelease(evt: ref<inkPointerEvent>) -> Bool {
    if !this.m_attached {
      return false;
    }
    let svc: ref<SSFService> = SSFService.Get();
    if evt.IsAction(n"SSFModifier") {
      svc.TrackCtrl(true, false, true, false, "menu release");
    }
    // the F release has passed every vanilla handler (post callback); the
    // window still closes only a few ticks later (queued item events)
    if evt.IsAction(n"SSFFocusSearch") {
      this.OnFocusKeyReleased("menu", evt.IsControlDown());
    }
    if evt.IsAction(n"SSFFilterMenu") && this.m_showFilters && svc.GetTarget(this.m_owner) == this {
      this.ToggleFlyout();
      return false;
    }
    if this.IsCapturing() && evt.IsAction(n"back") {
      this.RequestEscape();
      return false;
    }
    if IsDefined(this.m_flyout) {
      this.m_flyout.OnNavigate(evt);
    }
    return false;
  }
}
