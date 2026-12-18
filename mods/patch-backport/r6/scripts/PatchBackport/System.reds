// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One scriptable system per game session: owns the settings, applies the
// TweakDB changes and re-applies them when a setting changes. The script hooks
// (camera, Valentinos Frenzy, dual wield) read the settings through
// PB251System.Settings(game).
//
// The mod is for game 2.50. On 2.51 and later every fix is already in the game,
// so nothing is applied and every hook passes straight through (PB251Game).

module PatchBackport

@if(ModuleExists("CPModLog"))
import CPModLog.*

public abstract class PB251Game {
  // True when the game already has the 2.51 fixes. Detected by a record that
  // only exists since 2.51 (not one of this mod's records).
  public static func Has251Fixes() -> Bool {
    return IsDefined(TweakDBInterface.GetStatusEffectRecord(t"BaseStatusEffect.BoarCarver_Hemorrhage"));
  }
}

// Log line: CPModLog (optional native plugin CPModCore, file
// red4ext/logs/CPModCore/patch-backport.log) when present, else FTLog (which
// is not written to a file). Always-on lines: version detection only.
@if(ModuleExists("CPModLog"))
func PB251Write(line: String) {
  if !CPLog.Write("patch-backport", line) {
    FTLog("[PatchBackport] " + line);
  }
}

@if(!ModuleExists("CPModLog"))
func PB251Write(line: String) {
  FTLog("[PatchBackport] " + line);
}

public func PB251Log(msg: String) {
  PB251Write(msg);
}

public func PB251Debug(s: ref<PB251Settings>, msg: String) {
  if IsDefined(s) && s.debugLog {
    PB251Write(msg);
  }
}

public class PB251Tweak extends ScriptableTweak {
  protected cb func OnApply() -> Void {
    let s: ref<PB251Settings> = PB251Settings.Create();
    PB251Tweaks.Apply(s);
    s.Release();
  }
}

public class PB251System extends ScriptableSystem {
  private let m_settings: ref<PB251Settings>;
  private let m_inChange: Bool;

  public static func Get(game: GameInstance) -> ref<PB251System> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(n"PatchBackport.PB251System") as PB251System;
  }

  // The settings of the running session, or null (no session, or the game
  // already has the fixes).
  public static func Settings(game: GameInstance) -> ref<PB251Settings> {
    let sys: ref<PB251System> = PB251System.Get(game);
    if !IsDefined(sys) {
      return null;
    }
    return sys.m_settings;
  }

  public func OnAttach() {
    if PB251Game.Has251Fixes() {
      PB251Log("2.51 detected: game already has the fixes, mod does nothing");
      return;
    }
    this.m_settings = PB251Settings.Create();
    PB251Log("2.50 detected: fixes active");
    PB251RegisterChangeListener(this);
    PB251Tweaks.Apply(this.m_settings);
    PB251Debug(this.m_settings, "loaded v0.1.0 (session start)");
  }

  public func OnDetach() {
    PB251UnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
  }

  // Mod Settings calls this for every AcceptChanges of any mod. Applying is
  // idempotent (every step compares first), so a broadcast changes nothing.
  public func OnModSettingsChange() -> Void {
    if this.m_inChange || !IsDefined(this.m_settings) {
      return;
    }
    this.m_inChange = true;
    PB251Tweaks.Apply(this.m_settings);
    this.m_inChange = false;
  }
}
