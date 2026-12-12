// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The toolbar next to a list (DESIGN.md §3): a Codeware HubTextInput (the
// same atlas as the vanilla sort dropdown), a Filters button and a
// "shown / total" count. One toolbar per pane.
//
// Timers (search debounce, count refresh, Esc handling) are ink animations
// on invisible helper widgets, so they run in paused menus and need no game
// instance. Input focus: click the box or press the focus key (Ctrl+F,
// Input Loader). Enter or a click elsewhere leaves the box and keeps the
// text; Esc clears it and leaves the box, and the menu stays open.

module SortSearchFilter

import Codeware.UI.*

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

  protected cb func OnInputKey(event: ref<inkKeyInputEvent>) {
    if Equals(event.GetAction(), EInputAction.IACT_Press) && Equals(event.GetKey(), EInputKey.IK_Enter) {
      if IsDefined(this.owner) {
        this.owner.EndTyping();
      }
      return;
    }
    super.OnInputKey(event);
  }

  protected cb func OnHoverOver(event: ref<inkPointerEvent>) -> Bool {
    if IsDefined(this.owner) {
      this.owner.OnHovered();
    }
    return super.OnHoverOver(event);
  }
}

public class SSFToolbar extends inkCustomController {
  private let m_pane: ref<SSFPane>;
  private let m_owner: wref<inkGameController>;
  private let m_preferred: Bool;
  private let m_attached: Bool;
  private let m_panel: wref<inkHorizontalPanel>;
  private let m_input: ref<SSFSearchInput>;
  private let m_filterButton: wref<inkCanvas>;
  private let m_filterFrame: wref<inkImage>;
  private let m_filterLabel: wref<inkText>;
  private let m_filterHovered: Bool;
  private let m_count: wref<inkText>;
  private let m_debounceTimer: wref<inkRectangle>;
  private let m_countTimer: wref<inkRectangle>;
  private let m_escapeTimer: wref<inkRectangle>;
  private let m_debounceProxy: ref<inkAnimProxy>;
  private let m_countProxy: ref<inkAnimProxy>;
  private let m_escapeProxy: ref<inkAnimProxy>;
  private let m_countPending: Bool;
  private let m_escapePending: Bool;
  private let m_applyingSearch: Bool;
  private let m_flyout: ref<SSFFlyout>;
  private let m_flyoutHost: wref<inkCompoundWidget>;

  public static func Create(pane: ref<SSFPane>, owner: ref<inkGameController>, preferred: Bool) -> ref<SSFToolbar> {
    let self: ref<SSFToolbar> = new SSFToolbar();
    self.m_pane = pane;
    self.m_owner = owner;
    self.m_preferred = preferred;
    self.CreateInstance();
    pane.SetToolbar(self);
    return self;
  }

  public static func Font() -> String = "base\\gameplay\\gui\\fonts\\raj\\raj.inkfontfamily";

  // ------------------------------------------------------------ layout

  protected cb func OnCreate() {
    let s: ref<SSFSettings> = SSFService.Get().GetSettings();
    let panel: ref<inkHorizontalPanel> = new inkHorizontalPanel();
    panel.SetName(n"ssf_toolbar");
    panel.SetFitToContent(true);
    panel.SetVAlign(inkEVerticalAlign.Center);
    this.m_panel = panel;

    let input: ref<SSFSearchInput> = SSFSearchInput.Make(this);
    input.SetName(n"ssf_search");
    input.SetDefaultText("Search");
    input.SetMaxLength(64);
    input.SetWidth(Cast<Float>(s.boxWidth));
    input.Reparent(panel);
    input.RegisterToCallback(n"OnInput", this, n"OnSearchInput");
    this.m_input = input;

    this.m_filterButton = this.MakeFilterButton(panel);
    this.m_filterButton.SetMargin(inkMargin(16.0, 0.0, 0.0, 0.0));

    let count: ref<inkText> = new inkText();
    count.SetName(n"ssf_count");
    count.SetFontFamily(SSFToolbar.Font());
    count.SetFontStyle(n"Medium");
    count.SetFontSize(34);
    count.SetFitToContent(true);
    count.SetVAlign(inkEVerticalAlign.Center);
    count.SetMargin(inkMargin(16.0, 0.0, 0.0, 0.0));
    count.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    count.BindProperty(n"tintColor", n"MainColors.Red");
    count.SetVisible(s.showCount);
    count.Reparent(panel);
    this.m_count = count;

    this.m_debounceTimer = this.MakeTimerWidget(panel, n"ssf_t1");
    this.m_countTimer = this.MakeTimerWidget(panel, n"ssf_t2");
    this.m_escapeTimer = this.MakeTimerWidget(panel, n"ssf_t3");

    this.SetRootWidget(panel);
    this.UpdateFilterLabel();
  }

  private func MakeTimerWidget(parent: ref<inkCompoundWidget>, name: CName) -> wref<inkRectangle> {
    let r: ref<inkRectangle> = new inkRectangle();
    r.SetName(name);
    r.SetSize(Vector2(0.0, 0.0));
    r.SetOpacity(0.0);
    r.SetInteractive(false);
    r.Reparent(parent);
    return r;
  }

  private func MakeAtlasImage(parent: ref<inkCompoundWidget>, name: CName, part: CName, color: CName, opacity: Float) -> ref<inkImage> {
    let img: ref<inkImage> = new inkImage();
    img.SetName(name);
    img.SetAtlasResource(r"base\\gameplay\\gui\\common\\shapes\\atlas_shapes_sync.inkatlas");
    img.SetTexturePart(part);
    img.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    img.BindProperty(n"tintColor", color);
    img.SetOpacity(opacity);
    img.SetAnchor(inkEAnchor.Fill);
    img.SetNineSliceScale(true);
    img.SetNineSliceGrid(inkMargin(50.0, 30.0, 100.0, 30.0));
    img.Reparent(parent);
    return img;
  }

  private func MakeFilterButton(parent: ref<inkCompoundWidget>) -> wref<inkCanvas> {
    let button: ref<inkCanvas> = new inkCanvas();
    button.SetName(n"ssf_filters");
    button.SetSize(Vector2(300.0, 80.0));
    button.SetVAlign(inkEVerticalAlign.Center);
    button.SetInteractive(true);
    this.MakeAtlasImage(button, n"bg", n"sorting_bg", n"MainColors.Fullscreen_PrimaryBackgroundDarkest", 0.61);
    this.m_filterFrame = this.MakeAtlasImage(button, n"frame", n"sorting_fg", n"MainColors.Fullscreen_SecondaryBackground4", 1.0);
    let label: ref<inkText> = new inkText();
    label.SetName(n"label");
    label.SetFontFamily(SSFToolbar.Font());
    label.SetFontStyle(n"Medium");
    label.SetFontSize(38);
    label.SetLetterCase(textLetterCase.UpperCase);
    label.SetAnchor(inkEAnchor.Centered);
    label.SetAnchorPoint(Vector2(0.5, 0.5));
    label.SetFitToContent(true);
    label.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    label.BindProperty(n"tintColor", n"MainColors.Red");
    label.Reparent(button);
    this.m_filterLabel = label;
    button.RegisterToCallback(n"OnRelease", this, n"OnFilterButtonRelease");
    button.RegisterToCallback(n"OnHoverOver", this, n"OnFilterButtonHoverOver");
    button.RegisterToCallback(n"OnHoverOut", this, n"OnFilterButtonHoverOut");
    button.Reparent(parent);
    return button;
  }

  // ------------------------------------------------------------ attach / detach

  // parent: the row the toolbar joins. A canvas gets the toolbar anchored to
  // its right edge (rightMargin keeps clear of e.g. the money display); a
  // panel simply appends it after the sort dropdown.
  public func Attach(parent: wref<inkCompoundWidget>, rightMargin: Float, flyoutHost: wref<inkCompoundWidget>) -> Bool {
    if !IsDefined(parent) || !IsDefined(this.m_owner) {
      SSFLog("no place for the toolbar of the " + SSFPanes.Label(this.m_pane.id) + " list");
      return false;
    }
    let s: ref<SSFSettings> = SSFService.Get().GetSettings();
    this.Reparent(parent, this.m_owner);
    let panel: ref<inkHorizontalPanel> = this.m_panel;
    if parent.IsA(n"inkCanvas") {
      panel.SetAnchor(inkEAnchor.CenterRight);
      panel.SetAnchorPoint(Vector2(1.0, 0.5));
      panel.SetMargin(inkMargin(0.0, 0.0, rightMargin, 0.0));
    }
    panel.SetTranslation(Vector2(Cast<Float>(s.offsetX), Cast<Float>(s.offsetY)));
    this.m_flyoutHost = flyoutHost;
    let owner: ref<inkGameController> = this.m_owner;
    owner.RegisterToGlobalInputCallback(n"OnPostOnPress", this, n"OnGlobalPress");
    owner.RegisterToGlobalInputCallback(n"OnPostOnRelease", this, n"OnGlobalRelease");
    this.m_attached = true;
    SSFService.Get().Register(this);
    this.m_pane.countDirty = true;
    this.ScheduleCount();
    return true;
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
    if IsDefined(this.m_input) && this.m_input.IsFocused() {
      GameInstance.GetInkSystem().ResetFocus();
    }
    this.StopTimer(this.m_debounceProxy, n"OnDebounceDone");
    this.StopTimer(this.m_countProxy, n"OnCountDone");
    this.StopTimer(this.m_escapeProxy, n"OnEscapeDone");
    let owner: ref<inkGameController> = this.m_owner;
    if IsDefined(owner) {
      owner.UnregisterFromGlobalInputCallback(n"OnPostOnPress", this, n"OnGlobalPress");
      owner.UnregisterFromGlobalInputCallback(n"OnPostOnRelease", this, n"OnGlobalRelease");
    }
    this.m_pane.SetToolbar(null);
    if removeWidget {
      let root: wref<inkWidget> = this.GetRootWidget();
      if IsDefined(root) {
        let parent: wref<inkCompoundWidget> = root.GetParentWidget() as inkCompoundWidget;
        if IsDefined(parent) {
          parent.RemoveChild(root);
        }
      }
    }
    SSFDebug("detached from the " + SSFPanes.Label(this.m_pane.id) + " list");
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

  // ------------------------------------------------------------ state

  public func IsTyping() -> Bool {
    return this.m_attached && IsDefined(this.m_input) && this.m_input.IsFocused();
  }

  public func IsFlyoutOpen() -> Bool {
    return IsDefined(this.m_flyout);
  }

  public func IsCapturing() -> Bool {
    return this.m_attached && (this.IsTyping() || this.IsFlyoutOpen() || this.m_escapePending);
  }

  public func OnInputFocus(focused: Bool) {
    SSFService.Get().SetTyping(this, focused);
    SSFDebug("search box " + (focused ? "focused" : "left") + " (" + SSFPanes.Label(this.m_pane.id) + ")");
  }

  public func OnHovered() {
    SSFService.Get().SetTarget(this);
  }

  public func Focus() {
    if IsDefined(this.m_input) {
      this.CloseFlyout();
      this.m_input.RequestSetFocus();
    }
  }

  public func EndTyping() {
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
    if IsDefined(this.m_flyout) && !this.m_filterHovered && !this.m_flyout.IsHovered() {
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
    if StrLen(this.m_input.GetText()) > 0 {
      this.m_input.SetText("");
    }
    this.m_pane.SetSearch("");
    this.m_applyingSearch = false;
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
        this.m_count.SetText(IntToString(this.m_pane.Visible()) + " / " + IntToString(this.m_pane.Total()));
      }
    }
    this.ScheduleCount();
    return true;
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
    if IsDefined(this.m_filterFrame) {
      this.m_filterFrame.BindProperty(n"tintColor", n"MainColors.Red");
    }
    return false;
  }

  protected cb func OnFilterButtonHoverOut(evt: ref<inkPointerEvent>) -> Bool {
    this.m_filterHovered = false;
    if IsDefined(this.m_filterFrame) {
      this.m_filterFrame.BindProperty(n"tintColor", n"MainColors.Fullscreen_SecondaryBackground4");
    }
    return false;
  }

  public func ToggleFlyout() {
    if IsDefined(this.m_flyout) {
      this.CloseFlyout();
    } else {
      this.OpenFlyout();
    }
  }

  public func OpenFlyout() {
    if IsDefined(this.m_flyout) || !IsDefined(this.m_flyoutHost) {
      return;
    }
    this.EndTyping();
    let flyout: ref<SSFFlyout> = SSFFlyout.Make(this);
    flyout.Reparent(this.m_flyoutHost, this.m_owner);
    this.m_flyout = flyout;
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
    SSFService.Get().SetFlyout(this, false);
    this.UpdateFilterLabel();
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
    if evt.IsAction(n"SSFModifier") {
      svc.SetCtrl(true);
    }
    if evt.IsAction(n"SSFFocusSearch") && !this.IsTyping() && svc.GetTarget(this.m_owner) == this {
      if !svc.GetSettings().focusNeedsCtrl || svc.IsCtrlDown() {
        this.Focus();
      }
    }
    return false;
  }

  protected cb func OnGlobalRelease(evt: ref<inkPointerEvent>) -> Bool {
    if !this.m_attached {
      return false;
    }
    let svc: ref<SSFService> = SSFService.Get();
    if evt.IsAction(n"SSFModifier") {
      svc.SetCtrl(false);
    }
    if evt.IsAction(n"SSFFilterMenu") && svc.GetTarget(this.m_owner) == this {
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
