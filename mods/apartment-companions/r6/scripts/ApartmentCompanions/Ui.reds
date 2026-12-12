// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Output: on-screen messages, the two Mod Settings status rows, the debug log.

module ApartmentCompanions

// A short on-screen message through the vanilla UI_Notifications blackboard
// (the same channel the game uses for its own warning messages).
public func ApcoShowMessage(game: GameInstance, text: String, duration: Float) {
  if StrLen(text) == 0 {
    return;
  }
  let msg: SimpleScreenMessage;
  msg.isShown = true;
  msg.duration = duration;
  msg.message = text;
  msg.type = SimpleMessageType.Neutral;
  GameInstance
    .GetBlackboardSystem(game)
    .Get(GetAllBlackboardDefs().UI_Notifications)
    .SetVariant(GetAllBlackboardDefs().UI_Notifications.WarningMessage, ToVariant(msg), true);
}

// Logging through the vanilla FTLog native. Where its output lands depends on
// the installed redscript/RED4ext runtime [unverified for redscript 1.0.5].
public func ApcoLog(msg: String) {
  FTLog("[ApartmentCompanions] " + msg);
}

public func ApcoDebug(s: ref<ApcoSettings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    ApcoLog(msg);
  }
}

// Rewrites the status rows and switches "Hatch now" off. Mod Settings has no
// read-only row, so the rows are String settings: the new values are set on
// the config vars and accepted like a change made on the page (this also
// writes Mod Settings' user.ini). Skipped while the player has unsaved changes
// on a settings page, so their edits are never applied by accident.
// Returns true when Mod Settings accepted the values.
@if(ModuleExists("ModSettingsModule"))
public func ApcoWriteSettingRows(iguanaStatus: String, catStatus: String, clearHatchNow: Bool) -> Bool {
  let ms: ref<ModSettings> = ModSettings.GetInstance();
  if !IsDefined(ms) || ms.changesRequested {
    return false;
  }
  let mod: CName = n"Apartment Companions";
  let categories: array<CName> = ModSettings.GetCategories(mod);
  let changed: Bool = false;
  for category in categories {
    let vars: array<ref<ConfigVar>> = ModSettings.GetVars(mod, category);
    for v in vars {
      let name: CName = v.GetName();
      if Equals(name, n"iguanaStatus") || Equals(name, n"catStatus") {
        let text: String = Equals(name, n"iguanaStatus") ? iguanaStatus : catStatus;
        let sv: ref<ModConfigVarString> = v as ModConfigVarString;
        if IsDefined(sv) && NotEquals(sv.GetValue(), text) {
          sv.SetValue(text);
          changed = true;
        }
      } else if clearHatchNow && Equals(name, n"hatchNow") {
        let bv: ref<ModConfigVarBool> = v as ModConfigVarBool;
        if IsDefined(bv) && bv.GetValue() {
          bv.SetValue(false);
          changed = true;
        }
      }
    }
  }
  if changed {
    ModSettings.AcceptChanges();
  }
  return true;
}

@if(!ModuleExists("ModSettingsModule"))
public func ApcoWriteSettingRows(iguanaStatus: String, catStatus: String, clearHatchNow: Bool) -> Bool {
  return false;
}
