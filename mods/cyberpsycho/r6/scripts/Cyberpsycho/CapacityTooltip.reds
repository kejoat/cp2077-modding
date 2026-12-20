// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// v0.3.10 (issue #157): the tooltip of the capacity bar's blue part, in the
// look of the game's Edgerunner tooltip next to it. It is a second copy of
// that tooltip's widget (RipperdocBarTooltipEdgerunner), registered with the
// screen's tooltip manager under an own name the way the game registers its
// own ones: the manager places, shows and hides it, and the game's tooltips
// are never touched. Only the copy gets our texts and icon; the part about
// the perk tree is hidden in it.
//
// The icon is the mod's own picture (archive/pc/mod/cyberpsycho-ui.archive,
// made by assets/build.ps1). Without the archive the tooltip has no icon (the
// place closes, decided by the resource depot, never by the image itself).

module Cyberpsycho

// From the meter (logic controller) to the screen, which owns the tooltips.
public class CPOverloadHoverEvent extends Event {
  public let hint: String;
}

public abstract class CPOverloadTooltip {
  public static func Id() -> CName {
    return n"cyberpsychoOverload";
  }

  public static func Part() -> CName {
    return n"cyberpsychosis";
  }

  // The place of the picture closes only when the archive is known to be
  // missing (depot answer 0); present (1) or unknown (-1) keep it. Never judge
  // from the image itself: it holds its atlas only while visible, and hiding
  // releases it.
  public static func IconVisible(depot: Int32) -> Bool {
    return depot != 0;
  }

  // How long after the tooltip was shown the log asks whether the picture is there.
  public static func CheckSeconds() -> Float {
    return 0.5;
  }
}

// Is our atlas (and its texture) in the game's resources? 1 yes, 0 no,
// -1 unknown. Needs Codeware's ResourceDepot (optional).
@if(ModuleExists("Codeware"))
public func CPAtlasInDepot() -> Int32 {
  let depot: ref<ResourceDepot> = GameInstance.GetResourceDepot();
  if !IsDefined(depot) {
    return -1;
  }
  let atlas: Bool = depot.ResourceExists(r"cyberpsycho\\ui\\cyberpsycho_ui.inkatlas");
  let texture: Bool = depot.ResourceExists(r"cyberpsycho\\ui\\cyberpsycho_ui.xbm");
  if atlas && texture {
    return 1;
  }
  return 0;
}

@if(!ModuleExists("Codeware"))
public func CPAtlasInDepot() -> Int32 {
  return -1;
}

// Debug log only: is the picture loaded a moment after the tooltip was shown?
// Runs once per tooltip; never changes anything.
public class CPIconCheck extends DelayCallback {
  public let icon: wref<inkImage>;
  public let settings: ref<CPSettings>;

  public func Call() {
    if IsDefined(this.icon) {
      CPDebug(this.settings, "capacity tooltip: icon loaded "
        + FloatToString(CPOverloadTooltip.CheckSeconds()) + " s after show: "
        + (this.icon.IsTexturePartExist(CPOverloadTooltip.Part()) ? "yes" : "no"));
    }
  }
}

// Once per screen, next to the game's own tooltips (as SetupNamedWidgets).
@addMethod(gameuiTooltipsManager)
public final func CyberpsychoAddTooltip() -> Void {
  let parent: wref<inkWidget> = inkWidgetRef.Get(this.GetTooltipsContainerRef());
  if !IsDefined(parent) || IsDefined(this.GetNamedWidget(CPOverloadTooltip.Id())) {
    return;
  }
  let data: ref<TooltipSpawnedCallbackData> = new TooltipSpawnedCallbackData();
  data.index = -1;
  data.identifier = CPOverloadTooltip.Id();
  data.tooltipStyle = ETooltipsStyle.Menus;
  data.styleResRef = this.GetDefaultStyleResRef(ETooltipsStyle.Menus);
  this.AsyncSpawnFromExternal(parent, r"base\\gameplay\\gui\\common\\tooltip\\cyberdecktooltip.inkwidget",
    n"RipperdocBarTooltipEdgerunner", this, n"OnTooltipWidgetSpawned", data);
}

// False: our tooltip is not there (yet) or looks different from what we know.
@addMethod(gameuiTooltipsManager)
public final func CyberpsychoShowTooltip(data: ref<MessageTooltipData>, margin: inkMargin) -> Bool {
  let tooltip: wref<RipperdocBarTooltip> = this.GetNamedWidget(CPOverloadTooltip.Id()) as RipperdocBarTooltip;
  if !IsDefined(tooltip) || !tooltip.CyberpsychoFill(data.Title, data.Description) {
    return false;
  }
  this.AttachToCursor();
  // Its SetData ignores data of another kind, so the texts stay.
  this.ShowTooltip(tooltip, data, margin);
  return true;
}

@addField(RipperdocBarTooltip)
private let cpIcon: wref<inkImage>;

@addField(RipperdocBarTooltip)
private let cpDepot: Int32;

@addField(RipperdocBarTooltip)
private let cpDepotAsked: Bool;

// Only ever called for our own copy.
@addMethod(RipperdocBarTooltip)
public final func CyberpsychoFill(title: String, text: String) -> Bool {
  let root: wref<inkCompoundWidget> = this.GetRootCompoundWidget();
  if !IsDefined(root) {
    return false;
  }
  let all: wref<inkCompoundWidget> = root.GetWidgetByPathName(n"main/content/categories") as inkCompoundWidget;
  if !IsDefined(all) {
    return false;
  }
  let head: wref<inkText> = all.GetWidgetByPathName(n"titleHolder/title") as inkText;
  let body: wref<inkText> = all.GetWidgetByPathName(n"capacityText") as inkText;
  let row: wref<inkWidget> = all.GetWidgetByPathName(n"perks/perk1");
  let name: wref<inkText> = all.GetWidgetByPathName(n"perks/perk1/name") as inkText;
  let box: wref<inkCompoundWidget> = all.GetWidgetByPathName(n"perks/perk1/iconBox") as inkCompoundWidget;
  if !IsDefined(head) || !IsDefined(body) || !IsDefined(row) || !IsDefined(name) || !IsDefined(box) {
    return false;
  }
  head.SetText(title);
  body.SetText(text);
  name.SetText("Cyberpsychosis");
  // The yellow of a bought perk, no lock.
  row.SetState(n"Bought");
  this.CyberpsychoHide(all.GetWidgetByPathName(n"perks/stats"));
  this.CyberpsychoHide(all.GetWidgetByPathName(n"perks/line2"));
  this.CyberpsychoHide(all.GetWidgetByPathName(n"perks/perkTree"));
  if !IsDefined(this.cpIcon) {
    // Of the game's perk tile only its outline ("fg") stays, in front of our
    // picture: the same frame as on every perk icon.
    let i: Int32 = 0;
    while i < box.GetNumChildren() {
      if NotEquals(box.GetWidgetByIndex(i).GetName(), n"fg") {
        this.CyberpsychoHide(box.GetWidgetByIndex(i));
      }
      i += 1;
    }
    // The place of the game's perk tile: 125 x 116 in a box of 130 x 130.
    let icon: ref<inkImage> = new inkImage();
    icon.SetName(n"cyberpsycho_tile");
    icon.SetAtlasResource(r"cyberpsycho\\ui\\cyberpsycho_ui.inkatlas");
    icon.SetTexturePart(CPOverloadTooltip.Part());
    icon.SetFitToContent(false);
    icon.SetSize(Vector2(125.0, 116.0));
    icon.SetMargin(inkMargin(2.5, 7.0, 2.5, 7.0));
    icon.SetHAlign(inkEHorizontalAlign.Center);
    icon.SetVAlign(inkEVerticalAlign.Center);
    icon.SetContentHAlign(inkEHorizontalAlign.Fill);
    icon.SetContentVAlign(inkEVerticalAlign.Fill);
    icon.Reparent(box, 0);
    this.cpIcon = icon;
  }
  let s: ref<CPSettings> = CPGetSettings(GetGameInstance());
  if !this.cpDepotAsked {
    // Once per screen (the copy lives as long as the screen).
    this.cpDepot = CPAtlasInDepot();
    this.cpDepotAsked = true;
    CPDebug(s, "capacity tooltip: archive in the game's resources: "
      + (this.cpDepot == 1 ? "yes" : (this.cpDepot == 0 ? "no, the icon place closes" : "unknown (no Codeware), icon place kept")));
  }
  let show: Bool = CPOverloadTooltip.IconVisible(this.cpDepot);
  box.SetVisible(show);
  if show {
    // Hiding releases the atlas, so ask for it again every time, now that the box is visible.
    this.cpIcon.SetAtlasResource(r"cyberpsycho\\ui\\cyberpsycho_ui.inkatlas");
    this.cpIcon.SetTexturePart(CPOverloadTooltip.Part());
    if IsDefined(s) && s.debugLog {
      let check: ref<CPIconCheck> = new CPIconCheck();
      check.icon = this.cpIcon;
      check.settings = s;
      GameInstance.GetDelaySystem(GetGameInstance()).DelayCallback(check, CPOverloadTooltip.CheckSeconds(), false);
    }
  }
  return true;
}

@addMethod(RipperdocBarTooltip)
private final func CyberpsychoHide(widget: wref<inkWidget>) {
  if IsDefined(widget) {
    widget.SetVisible(false);
  }
}

// Right after the game has set up its own tooltips for the screen.
@wrapMethod(RipperDocGameController)
private final func Init() -> Void {
  wrappedMethod();
  let s: ref<CPSettings> = CPGetSettings(GetGameInstance());
  if IsDefined(s) && s.psychosisEnabled && IsDefined(this.m_TooltipsManager) {
    this.m_TooltipsManager.CyberpsychoAddTooltip();
  }
}

@addMethod(RipperDocGameController)
protected cb func OnCyberpsychoOverloadHover(evt: ref<CPOverloadHoverEvent>) -> Bool {
  if !this.m_isCapacityBarReady || !IsDefined(this.m_TooltipsManager) {
    return false;
  }
  let data: ref<MessageTooltipData> = new MessageTooltipData();
  data.Title = "Cyberpsychosis overload";
  data.Description = evt.hint;
  // No perk belongs to this part: the "view in perk tree" key does nothing.
  this.m_ripperdocHoverState = RipperdocHoverState.None;
  if !this.m_TooltipsManager.CyberpsychoShowTooltip(data, this.m_defaultTooltipsMargin) {
    // The game's small title + text tooltip, at the cursor too.
    this.m_TooltipsManager.AttachToCursor();
    this.m_TooltipsManager.ShowTooltip(0, data, this.m_defaultTooltipsMargin);
  }
  return false;
}
