// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Puts the markers into the vanilla dialogue list. DialogHubLogicController
// draws one hub (a list of options); UpdateDialogHubData runs on every change,
// also when only the selection moves. The vanilla method runs first and is not
// changed: the marker is an extra widget at the end of the option's row, so
// input, selection, the game's icons and the text colours stay as they are.

module JohnnyApproves

@addField(DialogHubLogicController)
private let m_jnaLogged: String;

@wrapMethod(DialogHubLogicController)
private final func UpdateDialogHubData() -> Void {
  wrappedMethod();
  this.JNAMarkChoices();
}

@addMethod(DialogHubLogicController)
public final func JNAMarkChoices() -> Void {
  let svc: ref<JNAService> = JNAService.Get();
  let s: ref<JNASettings>;
  let node: ref<JNANode>;
  let option: ref<JNAOption>;
  let choices: array<ListChoiceData> = this.m_data.choices;
  let count: Int32 = Min(ArraySize(choices), ArraySize(this.m_itemControllers));
  let active: Bool = true;
  let found: Int32;
  let relation: Int32;
  let ending: Int32;
  let i: Int32 = 0;
  let report: String;
  if !IsDefined(svc) {
    return;
  }
  s = svc.GetSettings();
  if count > 0 && (s.enabled || s.debugLog) && svc.EnsureReady(this) {
    node = svc.GetTable().FindNode(choices);
  }
  if IsDefined(node) && IsNameValid(node.fact) {
    active = JNAFact(node.fact) > 0;
  }
  while i < count {
    relation = 0;
    ending = 0;
    found = -1;
    if IsDefined(node) {
      found = node.Find(choices[i].localizedName);
    }
    if found >= 0 {
      option = node.options[found];
      if s.enabled && active {
        relation = JNAWanted(option.relation, s.markGood, s.markBad);
        ending = JNAWanted(option.ending, s.markRequired, s.markBlocking);
      }
    }
    this.m_itemControllers[i].JNASetMarker(relation, ending, s);
    if s.debugLog {
      report += "\n    [" + IntToString(i) + "] ";
      if found >= 0 {
        report += "id " + JNAIdText(option) + ", effect " + JNAEffectText(option.relation, option.ending)
          + ", marked as " + JNAEffectText(relation, ending);
      } else {
        report += "no id in the table";
      }
      report += " | " + choices[i].localizedName;
    }
    i += 1;
  }
  if s.debugLog && count > 0 && NotEquals(report, this.m_jnaLogged) {
    this.m_jnaLogged = report;
    JNALog("dialogue hub " + IntToString(this.m_data.id) + " '" + this.m_data.title + "', " + IntToString(count)
      + " options, node " + JNANodeText(node, active) + JNAFactsText(node) + report);
  }
}

@addField(DialogChoiceLogicController)
private let m_jnaMarker: wref<inkHorizontalPanel>;

@addField(DialogChoiceLogicController)
private let m_jnaKey: Int32;

// The rows are reused for other options, so every call sets or clears.
@addMethod(DialogChoiceLogicController)
public final func JNASetMarker(relation: Int32, ending: Int32, s: ref<JNASettings>) -> Void {
  let parent: wref<inkCompoundWidget>;
  let panel: ref<inkHorizontalPanel>;
  let key: Int32 = 0;
  if relation != 0 || ending != 0 {
    key = 1 + (relation + 1) + 3 * (ending + 1) + 9 * EnumInt(s.style) + 27 * s.iconSize;
    if s.spoilerLight {
      key = -key;
    }
  }
  if key == this.m_jnaKey {
    return;
  }
  this.m_jnaKey = key;
  if key == 0 {
    if IsDefined(this.m_jnaMarker) {
      this.m_jnaMarker.RemoveAllChildren();
      this.m_jnaMarker.SetVisible(false);
    }
    return;
  }
  if !IsDefined(this.m_jnaMarker) {
    parent = this.GetWidget(n"mainContent") as inkCompoundWidget;
    if !IsDefined(parent) {
      // Another mod's dialogue layout: the end of the row does as well.
      parent = this.GetRootCompoundWidget();
    }
    panel = new inkHorizontalPanel();
    panel.SetName(n"JNAMarker");
    panel.SetFitToContent(true);
    panel.SetVAlign(inkEVerticalAlign.Center);
    panel.SetMargin(inkMargin(12.0, 0.0, 0.0, 0.0));
    panel.Reparent(parent);
    this.m_jnaMarker = panel;
  }
  this.m_jnaMarker.RemoveAllChildren();
  if s.spoilerLight {
    this.JNAAddMark(n"relic_access_point", JNAWhite(), JNANeutral(), s);
  } else {
    if relation > 0 {
      this.JNAAddMark(n"devil_horns", JNAWhite(), HDRColor(0.20, 0.90, 0.45, 1.0), s);
    }
    if relation < 0 {
      this.JNAAddMark(n"failed", JNAWhite(), HDRColor(1.00, 0.55, 0.15, 1.0), s);
    }
    if ending > 0 {
      this.JNAAddMark(n"Allow", JNAWhite(), HDRColor(0.75, 0.50, 1.00, 1.0), s);
    }
    if ending < 0 {
      this.JNAAddMark(n"BackOut", JNAWhite(), HDRColor(1.00, 0.20, 0.25, 1.0), s);
    }
  }
  this.m_jnaMarker.SetVisible(true);
}

// A bar and/or an icon from the game's own map icon atlas.
@addMethod(DialogChoiceLogicController)
private final func JNAAddMark(part: CName, white: HDRColor, colour: HDRColor, s: ref<JNASettings>) -> Void {
  let bar: ref<inkRectangle>;
  let icon: ref<inkImage>;
  let size: Float = Cast<Float>(s.iconSize);
  if NotEquals(s.style, JNAStyle.Icon) {
    bar = new inkRectangle();
    bar.SetSize(Vector2(8.0, size));
    bar.SetVAlign(inkEVerticalAlign.Center);
    bar.SetMargin(inkMargin(0.0, 0.0, 8.0, 0.0));
    bar.SetTintColor(colour);
    bar.Reparent(this.m_jnaMarker);
  }
  if NotEquals(s.style, JNAStyle.Colour) {
    icon = new inkImage();
    icon.SetAtlasResource(r"base\\gameplay\\gui\\common\\icons\\mappin_icons.inkatlas");
    icon.SetTexturePart(part);
    icon.SetSize(Vector2(size, size));
    icon.SetVAlign(inkEVerticalAlign.Center);
    icon.SetMargin(inkMargin(0.0, 0.0, 10.0, 0.0));
    icon.SetTintColor(Equals(s.style, JNAStyle.Both) ? colour : white);
    icon.Reparent(this.m_jnaMarker);
  }
}

func JNAWhite() -> HDRColor {
  return HDRColor(0.95, 0.95, 0.95, 1.0);
}

func JNANeutral() -> HDRColor {
  return HDRColor(0.45, 0.85, 1.00, 1.0);
}

func JNAWanted(effect: Int32, plus: Bool, minus: Bool) -> Int32 {
  if effect > 0 && plus || effect < 0 && minus {
    return effect;
  }
  return 0;
}

func JNAFact(name: CName) -> Int32 {
  return GameInstance.GetQuestsSystem(GetGameInstance()).GetFact(name);
}

func JNAIdText(option: ref<JNAOption>) -> String {
  return ToString(option.id);
}

func JNAEffectText(relation: Int32, ending: Int32) -> String {
  let t: String = "";
  if relation > 0 {
    t = "good";
  }
  if relation < 0 {
    t = "bad";
  }
  if ending != 0 {
    if StrLen(t) > 0 {
      t += "+";
    }
    t += ending > 0 ? "needed" : "blocks";
  }
  return StrLen(t) > 0 ? t : "none";
}

func JNANodeText(node: ref<JNANode>, active: Bool) -> String {
  if !IsDefined(node) {
    return "none";
  }
  return node.Name() + (active ? "" : " (inactive: " + NameToString(node.fact) + " is 0)");
}

// What the choices are about, for checking the table in the game.
func JNAFactsText(node: ref<JNANode>) -> String {
  if !IsDefined(node) {
    return "";
  }
  let meta: JournalMetaQuestScriptedData = GameInstance.GetJournalManager(GetGameInstance()).GetMetaQuestData(gamedataMetaQuest.MetaQuest2);
  return ", relationship " + IntToString(Cast<Int32>(meta.percent)) + "% (steps " + IntToString(JNAFact(n"bg_metaquest2_tracking"))
    + "), facts: friend " + IntToString(JNAFact(n"sq032_johnny_friend"))
    + ", refused " + IntToString(JNAFact(n"sq031_05_refused"))
    + ", oath " + IntToString(JNAFact(n"q302_oath_pledged"))
    + ", songbird dead " + IntToString(JNAFact(n"q305_fact_songbird_dead"))
    + ", reed dead " + IntToString(JNAFact(n"q306_reed_killed"))
    + ", solo offer " + IntToString(JNAFact(n"q115_v_johnny_solo_ending_choice_added"));
}
