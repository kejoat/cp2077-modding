// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Adapter: the phone messages list (DESIGN.md §1 #11, 0.4.0). The menu is
// MessengerGameController; its contact list (SimpleMessengerContactsVirtual-
// ListController) shows ContactData rows (one per contact, or one per thread
// for contacts with several threads) through a SimpleMessengerContactDataView
// (no FilterItem; SortItem = quest first, unread first, newest first). Vanilla
// sorts once when the list is filled (PopulateData from OnPlayerAttach) and
// then switches sorting off.
//
// SSF swaps the view for SSFMessagesDataView (same source, same list) before
// the list is filled: search by contact name and thread title (with "Search
// descriptions too" also the message texts), SSF's own sort list (default,
// last message, contact name) and two filters (Unread, Quest). The toolbar
// sits at the top of the list's canvas; the scroll area moves down by its
// height.

module SortSearchFilter

@addField(ContactData)
public let ssf_row: ref<SSFRow>;

// Leaf code (issue #20 rules): both overrides only read the row cache.
public class SSFMessagesDataView extends SimpleMessengerContactDataView {
  public let ssf_pane: ref<SSFPane>;

  public func FilterItem(data: ref<IScriptable>) -> Bool {
    let pass: Bool = super.FilterItem(data);
    let pane: ref<SSFPane> = this.ssf_pane;
    if !IsDefined(pane) || !pane.EnterHook() {
      return pass;
    }
    pane.countDirty = true;
    let result: Bool = pass;
    if pass && pane.query.IsFiltering() {
      result = pane.AcceptMessage(data as ContactData);
    }
    pane.LeaveHook();
    return result;
  }

  public func SortItem(left: ref<IScriptable>, right: ref<IScriptable>) -> Bool {
    let pane: ref<SSFPane> = this.ssf_pane;
    if IsDefined(pane) && pane.query.IsSorting() && pane.EnterHook() {
      let a: ref<SSFRow> = SSFMessageRows.Get(left as ContactData, pane);
      let b: ref<SSFRow> = SSFMessageRows.Get(right as ContactData, pane);
      let ok: Bool = IsDefined(a) && IsDefined(b);
      let less: Bool = ok && pane.query.Less(a, b);
      pane.LeaveHook();
      if ok {
        return less;
      }
    }
    return super.SortItem(left, right);
  }
}

// Row cache of a messages entry, built once per entry (the list is filled
// with new objects every time the menu opens). Only reads.
public abstract class SSFMessageRows {
  // Bounds for the journal lookups (loop audit) and the searched text.
  public static func MaxEntries() -> Int32 = 400;
  public static func MaxText() -> Int32 = 8000;

  public static func Get(c: ref<ContactData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    if !IsDefined(c) {
      return null;
    }
    if !IsDefined(c.ssf_row) {
      c.ssf_row = SSFMessageRows.Build(c, pane);
    }
    return c.ssf_row;
  }

  public static func Build(c: ref<ContactData>, pane: ref<SSFPane>) -> ref<SSFRow> {
    let row: ref<SSFRow> = new SSFRow();
    row.name = UTF8StrLower(SSFTextRows.Loc(c.localizedName));
    row.search = row.name;
    if c.hasValidTitle {
      let title: String = SSFTextRows.Loc(c.localizedPreview);
      if StrLen(title) > 0 {
        row.search = row.search + "\n" + UTF8StrLower(title);
      }
    }
    if IsDefined(pane) && pane.searchDescriptions {
      let text: String = SSFMessageRows.Texts(c, pane.GetJournal());
      if StrLen(text) > 0 {
        row.search = row.search + "\n" + UTF8StrLower(StrLeft(text, SSFMessageRows.MaxText()));
      }
    }
    row.time = Cast<Float>(GameTime.GetSeconds(c.timeStamp));
    if ArraySize(c.unreadMessages) > 0 {
      row.staticBits = row.staticBits | SSFFacet.CanEquip();
    }
    if c.questRelated {
      row.staticBits = row.staticBits | SSFFacet.Quest();
    }
    return row;
  }

  // The texts of the entry's messages and replies: the thread of a
  // multi-thread contact, else every message of the contact.
  public static func Texts(c: ref<ContactData>, journal: ref<JournalManager>) -> String {
    if !IsDefined(journal) {
      return "";
    }
    let messages: array<wref<JournalEntry>>;
    let replies: array<wref<JournalEntry>>;
    let conversation: wref<JournalEntry>;
    if Equals(c.type, MessengerContactType.MultiThread) && c.conversationHash != 0 {
      conversation = journal.GetEntry(Cast<Uint32>(c.conversationHash));
    }
    if IsDefined(conversation) {
      journal.GetMessagesAndChoices(conversation, messages, replies);
    } else {
      let contact: wref<JournalEntry> = journal.GetEntry(Cast<Uint32>(c.hash));
      if !IsDefined(contact) {
        return "";
      }
      journal.GetFlattenedMessagesAndChoices(contact, messages, replies);
    }
    return SSFMessageRows.EntryTexts(messages) + SSFMessageRows.EntryTexts(replies);
  }

  private static func EntryTexts(entries: array<wref<JournalEntry>>) -> String {
    let out: String = "";
    let n: Int32 = Min(ArraySize(entries), SSFMessageRows.MaxEntries());
    let i: Int32 = 0;
    while i < n {
      let text: String = "";
      let message: wref<JournalPhoneMessage> = entries[i] as JournalPhoneMessage;
      if IsDefined(message) {
        text = message.GetText();
      } else {
        let choice: wref<JournalPhoneChoiceEntry> = entries[i] as JournalPhoneChoiceEntry;
        if IsDefined(choice) {
          text = choice.GetText();
        }
      }
      if StrLen(text) > 0 {
        out = out + "\n" + SSFTextRows.Loc(text);
      }
      if StrLen(out) > SSFMessageRows.MaxText() {
        return out;
      }
      i += 1;
    }
    return out;
  }
}

// ---------------------------------------------------------------- view swap

@addMethod(SimpleMessengerContactsVirtualListController)
public final func SSFSwapDataView() -> ref<SSFMessagesDataView> {
  let current: ref<SSFMessagesDataView> = this.m_dataView as SSFMessagesDataView;
  if IsDefined(current) {
    return current;
  }
  let old: ref<SimpleMessengerContactDataView> = this.m_dataView;
  if !IsDefined(old) || !IsDefined(this.m_dataSource) {
    return null;
  }
  let view: ref<SSFMessagesDataView> = new SSFMessagesDataView();
  view.Setup();
  view.SetSource(this.m_dataSource);
  if old.IsSortingEnabled() {
    view.EnableSorting();
  } else {
    view.DisableSorting();
  }
  this.SetSource(view);
  old.SetSource(null);
  this.m_dataView = view;
  return view;
}

@addMethod(SimpleMessengerContactsVirtualListController)
public final func SSFGetSource() -> ref<ScriptableDataSource> {
  return this.m_dataSource;
}

// ---------------------------------------------------------------- attach

// Before vanilla fills the list (PopulateData inside OnPlayerAttach), so the
// first sort already uses a remembered SSF sort. Safe start: IsViewActive
// arms SSF only in a running game.
@wrapMethod(MessengerGameController)
protected cb func OnPlayerAttach(playerPuppet: ref<GameObject>) -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) && IsDefined(this.m_listController) && IsDefined(playerPuppet)
    && svc.IsViewActive(SSFViewKind.Messages) && svc.BeginSetup() {
    let view: ref<SSFMessagesDataView> = this.m_listController.SSFSwapDataView();
    if IsDefined(view) && !IsDefined(view.ssf_pane) {
      let journal: ref<JournalManager> = GameInstance.GetJournalManager(playerPuppet.GetGame());
      let pane: ref<SSFPane> = SSFPane.CreateMessages(view, this.m_listController.SSFGetSource(), journal);
      this.SSFAttachToolbar(pane);
    }
    svc.EndSetup();
  }
  return wrappedMethod(playerPuppet);
}

// contact > holder > list > container (canvas, 1320 x 1600) > scrollarea >
// virtualList; the scroll bar is a sibling of container in list. The toolbar
// goes to the top left of the canvas; the scroll area and the scroll bar move
// down by 90 and get 90 shorter, so the list's bottom edge stays (0.4.1).
@addMethod(MessengerGameController)
private final func SSFAttachToolbar(pane: ref<SSFPane>) {
  let listWidget: wref<inkWidget> = this.m_listController.GetRootWidget();
  let scroll: wref<inkCompoundWidget> = SSFLayout.FindAncestor(listWidget, n"scrollarea", 2);
  let canvas: wref<inkCompoundWidget> = SSFLayout.FindAncestor(listWidget, n"container", 3);
  if !IsDefined(scroll) || !IsDefined(canvas) {
    SSFLog("messages layout not recognised: no search box there");
    return;
  }
  let place: ref<SSFPlacement> = SSFPlacement.Make(canvas, SSFPlace.CanvasTop, this.GetRootCompoundWidget());
  let shift: Float = SSFRowMath.Shift(0.0, 10.0);
  let scrollMargin: inkMargin = scroll.GetMargin();
  place.AddPush(scroll, scrollMargin.top + shift);
  place.shrinkBy = SSFRowMath.ShrinkBy(shift, 0.0);
  place.AddShrink(scroll);
  let list: wref<inkCompoundWidget> = SSFLayout.FindAncestor(listWidget, n"list", 4);
  if IsDefined(list) {
    let bar: wref<inkWidget> = list.GetWidgetByPathName(n"scrollbar");
    if IsDefined(bar) {
      let barMargin: inkMargin = bar.GetMargin();
      place.AddPush(bar, barMargin.top + shift);
      place.AddShrink(bar);
    }
  }
  place.maxWidth = 1320.0;
  let toolbar: ref<SSFToolbar> = SSFToolbar.Create(pane, this, true);
  toolbar.Attach(place);
}

@wrapMethod(MessengerGameController)
protected cb func OnUninitialize() -> Bool {
  let svc: ref<SSFService> = SSFService.Get();
  if IsDefined(svc) {
    svc.DetachOwner(this, false);
  }
  return wrappedMethod();
}

// ---------------------------------------------------------------- input guard
// While typing: "back" clears the box instead of closing the messages, and a
// reply is not sent (the reply list reacts to keys of its own).

@wrapMethod(MessengerGameController)
protected cb func OnBack(userData: ref<IScriptable>) -> Bool {
  if SSFGuardHotkey("messages back") {
    return false;
  }
  return wrappedMethod(userData);
}

@wrapMethod(MessengerDialogViewController)
protected cb func OnPlayerReplyActivated(index: Int32, target: ref<ListItemController>) -> Bool {
  if SSFGuardActivate("messages reply") {
    return false;
  }
  return wrappedMethod(index, target);
}
