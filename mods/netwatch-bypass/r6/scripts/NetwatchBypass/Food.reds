// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Food and drinks (issue #175): longer buffs, accumulating time, and hours in
// the buff timers. The wrapped classes are the same in the 2.50 and 2.51
// scripts.
//
// Normal food applies BaseStatusEffect.WellFed, drinks BaseStatusEffect.Sated
// (450 s each). Alcohol, boosters and Phantom Liberty's special foods apply
// other effects, so they never match here.
//
// How it works (0.2.13; what the owner's logs of 0.2.11 and 0.2.12 on 2.50
// showed is marked "seen"):
//   1. The game applies an effect some frames after it was asked to (seen),
//      with the duration it read when the game started; a duration written
//      later has no effect (seen). So while a food option is on, the effect's
//      `duration` points to a group of this mod with a fixed 4 hours
//      (snapshots.yaml), the most any setting allows, set when TweakDB loads.
//   2. The item actions Eat, Drink and Consume are all a ConsumeAction,
//      whoever starts them. Before it runs, the wanted time is computed from
//      the time that is left.
//   3. When the game reports the effect as applied to the player, the time is
//      cut to the wanted one with SetStatusEffectRemainingDuration (vanilla
//      does the same from this event for quickhacks on NPCs).
//   4. Timed checks look at the result, try again, and log FAILED if it stays
//      wrong, also with the debug log off.
// A fresh 4 hour buff without a use of the mod (a scene, or food after the
// options were turned off in a running game) is cut to one item's time. The
// game restores a saved buff with its saved time and duration (seen); buffs
// that come with a load are never touched.
// Only the time changes: the effect keeps its single stack.

module NetwatchBypass

// Which duration group the effects use in TweakDB.
public abstract class NWBFoodTime {
  private static func OwnGroup(effect: TweakDBID) -> TweakDBID {
    return effect == NWBFood.Drink() ? t"NetwatchBypass.DrinkDuration" : t"NetwatchBypass.FoodDuration";
  }

  private static func Snapshot(effect: TweakDBID) -> TweakDBID {
    return effect == NWBFood.Drink() ? t"NetwatchBypass.Vanilla_Sated" : t"NetwatchBypass.Vanilla_WellFed";
  }

  private static func Group(record: TweakDBID) -> TweakDBID {
    return TweakDBInterface.GetForeignKey(record + t".duration", TDBID.None());
  }

  // Sum of a duration group's additive modifiers, as TweakDB holds them now.
  private static func GroupSeconds(group: TweakDBID) -> Float {
    let sum: Float = 0.0;
    let mods: array<TweakDBID> = TweakDBInterface.GetForeignKeyArray(group + t".statModifiers");
    for m in mods {
      if Equals(TweakDBInterface.GetCName(m + t".modifierType", n""), n"Additive") {
        sum += TweakDBInterface.GetFloat(m + t".value", 0.0);
      }
    }
    return sum;
  }

  // The duration without this mod (450 s, or what another mod made of it).
  // 0 = none or endless.
  public static func OriginalSeconds(effect: TweakDBID) -> Float {
    return MaxF(NWBFoodTime.GroupSeconds(NWBFoodTime.Group(NWBFoodTime.Snapshot(effect))), 0.0);
  }

  // The duration TweakDB holds now (for the log). The game may still use the
  // one from its start.
  public static func CurrentSeconds(effect: TweakDBID) -> Float {
    return NWBFoodTime.GroupSeconds(NWBFoodTime.Group(effect));
  }

  // When TweakDB loads (before any save and before the game reads it), at
  // session start and with every settings apply. Changes something only when
  // the options go on or off, not between two active values.
  public static func Apply(s: ref<NWBSettings>) {
    NWBFoodTime.ApplyEffect(s, NWBFood.Food());
    NWBFoodTime.ApplyEffect(s, NWBFood.Drink());
  }

  private static func ApplyEffect(s: ref<NWBSettings>, effect: TweakDBID) {
    let group: TweakDBID = NWBFoodTime.OwnGroup(effect);
    let own: Bool = NWBFoodTime.Group(effect) == group;
    let on: Bool = false;
    if !own {
      NWBFoodTime.Remember(effect);
    }
    if IsDefined(s) && NWBMath.FoodActive(s.foodMinutes, EnumInt(s.foodMaxAccumulated)) {
      let item: Float = NWBFood.ItemSeconds(s, effect);
      // Endless, or longer than 4 hours through another mod: stays as it is.
      on = item > 0.0 && item <= NWBMath.FoodRaisedSeconds();
    }
    if Equals(on, own) {
      return;
    }
    if on && NWBFoodTime.GroupSeconds(group) <= 0.0 {
      NWBLog(NWBFood.Name(effect) + ": FAILED, the mod's TweakDB records are missing (r6/tweaks/NetwatchBypass/snapshots.yaml)");
      return;
    }
    let target: TweakDBID = on ? group : NWBFoodTime.Group(NWBFoodTime.Snapshot(effect));
    if !TweakDBManager.SetFlat(effect + t".duration", ToVariant(target)) {
      NWBLog(NWBFood.Name(effect) + ": FAILED, could not change the effect's duration in TweakDB");
      return;
    }
    TweakDBManager.UpdateRecord(effect);
    NWBDebug(s, NWBFood.Name(effect) + ": effect duration in TweakDB " + (on ? "raised to " : "back to the game's ")
      + FloatToString(NWBFoodTime.CurrentSeconds(effect)) + " s");
  }

  // Another mod may have pointed the effect to its own group after the
  // snapshot was cloned: that one comes back when the options are off.
  private static func Remember(effect: TweakDBID) {
    let live: TweakDBID = NWBFoodTime.Group(effect);
    let snapshot: TweakDBID = NWBFoodTime.Snapshot(effect);
    if TDBID.IsValid(live) && TDBID.IsValid(NWBFoodTime.Group(snapshot)) && NWBFoodTime.Group(snapshot) != live {
      TweakDBManager.SetFlat(snapshot + t".duration", ToVariant(live));
      TweakDBManager.UpdateRecord(snapshot);
    }
  }
}

public abstract class NWBFood {
  public static func Food() -> TweakDBID {
    return t"BaseStatusEffect.WellFed";
  }

  public static func Drink() -> TweakDBID {
    return t"BaseStatusEffect.Sated";
  }

  public static func IsFoodEffect(effect: TweakDBID) -> Bool {
    return effect == NWBFood.Food() || effect == NWBFood.Drink();
  }

  // Start of every log line of this feature.
  public static func Name(effect: TweakDBID) -> String {
    return effect == NWBFood.Drink() ? "food buff Sated" : "food buff WellFed";
  }

  // Does this item action apply the effect?
  public static func Applies(const effects: script_ref<array<wref<ObjectActionEffect_Record>>>, effect: TweakDBID) -> Bool {
    let i: Int32 = 0;
    while i < ArraySize(Deref(effects)) {
      if IsDefined(Deref(effects)[i]) && IsDefined(Deref(effects)[i].StatusEffect())
        && Deref(effects)[i].StatusEffect().GetID() == effect {
        return true;
      }
      i += 1;
    }
    return false;
  }

  // Seconds left of the effect, 0 when it does not run.
  public static func Remaining(player: ref<PlayerPuppet>, effect: TweakDBID) -> Float {
    let running: ref<StatusEffect> = StatusEffectHelper.GetStatusEffectByID(player, effect);
    if !IsDefined(running) {
      return 0.0;
    }
    return MaxF(running.GetRemainingDuration(), 0.0);
  }

  // The duration the running effect was applied with, 0 when it does not run.
  public static func Total(player: ref<PlayerPuppet>, effect: TweakDBID) -> Float {
    let running: ref<StatusEffect> = StatusEffectHelper.GetStatusEffectByID(player, effect);
    if !IsDefined(running) {
      return 0.0;
    }
    return running.GetTotalDuration();
  }

  // For the log: "1799.5 of 1800 s", or "not running".
  public static func State(player: ref<PlayerPuppet>, effect: TweakDBID) -> String {
    if !IsDefined(StatusEffectHelper.GetStatusEffectByID(player, effect)) {
      return "not running";
    }
    return FloatToString(NWBFood.Remaining(player, effect)) + " of " + FloatToString(NWBFood.Total(player, effect)) + " s";
  }

  // Seconds one item gives: the slider, or at its default the duration
  // without this mod. Never the raised one. 0 = leave it alone.
  public static func ItemSeconds(s: ref<NWBSettings>, effect: TweakDBID) -> Float {
    if !NWBMath.FoodIsVanillaDuration(s.foodMinutes) {
      return NWBMath.FoodSeconds(s.foodMinutes);
    }
    return NWBFoodTime.OriginalSeconds(effect);
  }

  // Before the game applies the effect: computes the wanted time. Returns it,
  // 0 = the game alone handles this use.
  public static func BeforeUse(sys: ref<NetwatchBypassSystem>, player: ref<PlayerPuppet>, effect: TweakDBID) -> Float {
    let s: ref<NWBSettings> = sys.GetSettings();
    // While a use is still being applied the game reports an old time, so
    // several items eaten in the backpack count from the wanted time.
    let pending: Float = sys.FoodPending(effect);
    let left: Float = pending > 0.0 ? pending : NWBFood.Remaining(player, effect);
    let item: Float = NWBFood.ItemSeconds(s, effect);
    let target: Float = NWBMath.FoodTarget(left, item, NWBMath.FoodMaxSeconds(EnumInt(s.foodMaxAccumulated)));
    if target <= 0.0 {
      return 0.0;
    }
    let line: String = NWBFood.Name(effect) + " use: before " + NWBFood.State(player, effect) + ", counted as "
      + FloatToString(left) + " s, one item " + FloatToString(item) + " s, target " + FloatToString(target) + " s";
    // A buff that was applied with a shorter duration (before the option was
    // on, or from an older save) may keep it on a refresh: applied anew. Same
    // order as in the game's own code: remove, then apply.
    if IsDefined(StatusEffectHelper.GetStatusEffectByID(player, effect)) && NWBFood.Total(player, effect) < target - 1.0 {
      line += ", old buff removed: " + BoolToString(StatusEffectHelper.RemoveStatusEffect(player, effect));
    }
    NWBDebug(s, line);
    return target;
  }

  // Remembers the wanted time and starts the timed checks.
  public static func Watch(sys: ref<NetwatchBypassSystem>, player: ref<PlayerPuppet>, effect: TweakDBID, target: Float) {
    sys.StartFoodUse(effect, target);
    let check: ref<NWBFoodCheckCallback> = new NWBFoodCheckCallback();
    check.game = player.GetGame();
    check.id = player.GetEntityID();
    check.effect = effect;
    check.target = target;
    check.use = sys.FoodUse(effect);
    check.started = EngineTime.ToFloat(GameInstance.GetEngineTime(player.GetGame()));
    check.step = 1;
    NWBFood.Schedule(check);
  }

  // Always a timed DelayCallback: a DelayCallbackNextFrame posted from inside
  // a delay callback never runs (0.2.12 lost its checks that way). Should the
  // delay stand still in a paused menu, so does the buff, and the wanted time
  // stays remembered until the check runs.
  public static func Schedule(check: ref<NWBFoodCheckCallback>) {
    GameInstance.GetDelaySystem(check.game).DelayCallback(check, NWBMath.FoodCheckDelay(check.step), false);
  }

  // Sets the time and returns a text for the log.
  public static func SetTime(player: ref<PlayerPuppet>, effect: TweakDBID, seconds: Float) -> String {
    let accepted: Bool = GameInstance
      .GetStatusEffectSystem(player.GetGame())
      .SetStatusEffectRemainingDuration(player.GetEntityID(), effect, seconds);
    return "set to " + FloatToString(seconds) + " s: setter returned " + BoolToString(accepted) + ", right after it "
      + NWBFood.State(player, effect);
  }

  // The game reports the effect as applied to the player (new or refreshed).
  public static func OnApplied(player: ref<PlayerPuppet>, evt: ref<ApplyStatusEffectEvent>) {
    if !IsDefined(evt) || !IsDefined(evt.staticData) || !NWBFood.IsFoodEffect(evt.staticData.GetID()) {
      return;
    }
    let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(player.GetGame());
    if !IsDefined(sys) || !IsDefined(sys.GetSettings()) {
      return;
    }
    let effect: TweakDBID = evt.staticData.GetID();
    let line: String = NWBFood.Name(effect) + " applied (" + (evt.isNewApplication ? "new" : "refreshed")
      + (evt.isAppliedOnSpawn ? ", on spawn" : "") + "): " + NWBFood.State(player, effect);
    let target: Float = sys.FoodPending(effect);
    if evt.isAppliedOnSpawn || (target <= 0.0 && !sys.IsFoodReady()) {
      NWBDebug(sys.GetSettings(), line + ", comes with the load, not changed");
      return;
    }
    if target > 0.0 {
      line += ", " + NWBFood.SetTime(player, effect, target);
      sys.SetFoodApplied(effect, true);
      NWBDebug(sys.GetSettings(), line);
      return;
    }
    let item: Float = NWBFood.ItemSeconds(sys.GetSettings(), effect);
    if NWBMath.FoodNeedsTrim(NWBFood.Remaining(player, effect), NWBFood.Total(player, effect), item) {
      line += ", no use of the mod, " + NWBFood.SetTime(player, effect, item);
      NWBFood.Watch(sys, player, effect, item);
      sys.SetFoodApplied(effect, true);
    }
    NWBDebug(sys.GetSettings(), line);
  }

  // Player ready after a load: what the game restored.
  public static func LogRestored(s: ref<NWBSettings>, player: ref<PlayerPuppet>) {
    NWBDebug(s, NWBFood.Name(NWBFood.Food()) + " on load: " + NWBFood.State(player, NWBFood.Food())
      + ", effect duration in TweakDB " + FloatToString(NWBFoodTime.CurrentSeconds(NWBFood.Food())) + " s");
    NWBDebug(s, NWBFood.Name(NWBFood.Drink()) + " on load: " + NWBFood.State(player, NWBFood.Drink())
      + ", effect duration in TweakDB " + FloatToString(NWBFoodTime.CurrentSeconds(NWBFood.Drink())) + " s");
  }

  // Item tooltip: does this item's Eat or Drink action give one of the two
  // buffs? Read from the item's record, so alcohol, boosters and the special
  // foods stay out.
  public static func IsFoodItem(item: TweakDBID) -> Bool {
    let record: ref<Item_Record> = TweakDBInterface.GetItemRecord(item);
    if !IsDefined(record) {
      return false;
    }
    let actions: array<wref<ObjectAction_Record>>;
    record.ObjectActions(actions);
    let i: Int32 = 0;
    while i < ArraySize(actions) {
      let effects: array<wref<ObjectActionEffect_Record>>;
      ArrayClear(effects);
      if IsDefined(actions[i]) {
        actions[i].CompletionEffects(effects);
      }
      if NWBFood.Applies(effects, NWBFood.Food()) || NWBFood.Applies(effects, NWBFood.Drink()) {
        return true;
      }
      i += 1;
    }
    return false;
  }

  // Seconds the tooltip of this item should show, -1 = as the game shows it.
  public static func TooltipSeconds(item: TweakDBID) -> Float {
    let s: ref<NWBSettings> = NWBGetSettings(GetGameInstance());
    if !IsDefined(s) || NWBMath.FoodIsVanillaDuration(s.foodMinutes) || !NWBFood.IsFoodItem(item) {
      return -1.0;
    }
    return NWBMath.FoodSeconds(s.foodMinutes);
  }
}

// One timed check of a use (one new object per step, nothing shared).
public class NWBFoodCheckCallback extends DelayCallback {
  public let game: GameInstance;
  public let id: EntityID;
  public let effect: TweakDBID;
  public let target: Float;
  public let use: Int32;
  public let started: Float;
  public let step: Int32;

  private func Next() {
    let check: ref<NWBFoodCheckCallback> = new NWBFoodCheckCallback();
    check.game = this.game;
    check.id = this.id;
    check.effect = this.effect;
    check.target = this.target;
    check.use = this.use;
    check.started = this.started;
    check.step = this.step + 1;
    NWBFood.Schedule(check);
  }

  public func Call() {
    let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(this.game);
    // A newer use has its own checks.
    if !IsDefined(sys) || !IsDefined(sys.GetSettings()) || sys.FoodUse(this.effect) != this.use {
      return;
    }
    let player: ref<PlayerPuppet> = GameInstance.FindEntityByID(this.game, this.id) as PlayerPuppet;
    if !IsDefined(player) {
      sys.EndFoodUse(this.effect);
      return;
    }
    let applied: Bool = sys.FoodApplied(this.effect);
    let left: Float = NWBFood.Remaining(player, this.effect);
    let elapsed: Float = EngineTime.ToFloat(GameInstance.GetEngineTime(this.game)) - this.started;
    let line: String = NWBFood.Name(this.effect) + " check " + IntToString(this.step) + ": "
      + NWBFood.State(player, this.effect) + ", target " + FloatToString(this.target) + " s, applied event: "
      + BoolToString(applied);
    // Not applied yet: the first check only waits, the old buff is still there.
    if !applied && this.step == 1 {
      NWBDebug(sys.GetSettings(), line + ", waiting");
      this.Next();
      return;
    }
    if NWBMath.FoodTimeOk(left, this.target, elapsed) {
      NWBDebug(sys.GetSettings(), line + ", OK");
      sys.EndFoodUse(this.effect);
      return;
    }
    if this.step >= 3 {
      if left > 0.0 && NWBFood.Total(player, this.effect) < this.target - 1.0 {
        line += ", FAILED: the game still uses the duration from its start, restart the game once";
      } else {
        line += ", FAILED";
      }
      NWBLog(line);
      sys.EndFoodUse(this.effect);
      return;
    }
    if left > 0.0 {
      line += ", wrong, " + NWBFood.SetTime(player, this.effect, this.target);
    }
    NWBDebug(sys.GetSettings(), line);
    this.Next();
  }
}

// ---------------------------------------------------------------- eat, drink

@wrapMethod(ConsumeAction)
protected func ProcessStatusEffects(const actionEffects: script_ref<array<wref<ObjectActionEffect_Record>>>, gameInstance: GameInstance) -> Void {
  let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(gameInstance);
  let player: ref<PlayerPuppet> = this.GetExecutor() as PlayerPuppet;
  let foodTarget: Float = 0.0;
  let drinkTarget: Float = 0.0;
  if IsDefined(sys) && IsDefined(player) && sys.FoodActive() {
    if NWBFood.Applies(actionEffects, NWBFood.Food()) {
      foodTarget = NWBFood.BeforeUse(sys, player, NWBFood.Food());
    }
    if NWBFood.Applies(actionEffects, NWBFood.Drink()) {
      drinkTarget = NWBFood.BeforeUse(sys, player, NWBFood.Drink());
    }
  }
  // Before the game's code: the applied event must find the wanted time.
  if foodTarget > 0.0 {
    NWBFood.Watch(sys, player, NWBFood.Food(), foodTarget);
  }
  if drinkTarget > 0.0 {
    NWBFood.Watch(sys, player, NWBFood.Drink(), drinkTarget);
  }
  wrappedMethod(actionEffects, gameInstance);
}

// Arrives for a new and for a refreshed effect, and for the ones a save brings.
@wrapMethod(PlayerPuppet)
protected cb func OnStatusEffectApplied(evt: ref<ApplyStatusEffectEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  NWBFood.OnApplied(this, evt);
  return result;
}

// -------------------------------------------------------------- item tooltip

// Backpack and other lists of UIInventoryItem.
@wrapMethod(UIInventoryItemStatsManager)
private final func InternalFetchStatByType(statType: gamedataStatType, statId: TweakDBID, skipEmpty: Bool) -> ref<UIInventoryItemStat> {
  let stat: ref<UIInventoryItemStat> = wrappedMethod(statType, statId, skipEmpty);
  if IsDefined(stat) && Equals(statType, gamedataStatType.MaxDuration) && IsDefined(this.m_gameItemData) {
    let seconds: Float = NWBFood.TooltipSeconds(ItemID.GetTDBID(this.m_gameItemData.GetID()));
    if seconds > 0.0 {
      stat.Value = seconds;
    }
  }
  return stat;
}

// The older tooltip data (loot on the ground and some menus).
@wrapMethod(MinimalItemTooltipData)
public final static func FromInventoryTooltipData(tooltipData: ref<InventoryTooltipData>) -> ref<MinimalItemTooltipData> {
  let result: ref<MinimalItemTooltipData> = wrappedMethod(tooltipData);
  if !IsDefined(result) {
    return result;
  }
  let i: Int32 = 0;
  while i < ArraySize(result.stats) {
    if IsDefined(result.stats[i]) && Equals(result.stats[i].type, gamedataStatType.MaxDuration) {
      let seconds: Float = NWBFood.TooltipSeconds(result.itemTweakID);
      if seconds > 0.0 {
        result.stats[i].value = seconds;
      }
    }
    i += 1;
  }
  return result;
}

// --------------------------------------------------------------- buff timers

// HUD buff bar. The vanilla text drops the hours (1 h 00 m 30 s reads "30"),
// so they are added from one hour up, in the same style: 1:00:30. Below one
// hour the game's text is not touched.
@wrapMethod(buffListItemLogicController)
private final func SetTimeText(f: Float) -> Void {
  wrappedMethod(f);
  let text: String = NWBMath.TimerText(Cast<Int32>(f));
  if NotEquals(text, "") {
    inkTextRef.SetText(this.m_timeLabel, text);
  }
}

// The icon drains over the time one item gives; while more is left it is full.
// The game's own total is the upper bound (0.2.11 compared with a time the game
// did not accept), and 4 hours never count as full. With the game's own
// duration and the default settings this gives exactly the game's values.
@wrapMethod(buffListItemLogicController)
private final func SetTimeFill(time: Float, totalTime: Float) -> Void {
  if IsDefined(this.m_statusEffectRecord) && NWBFood.IsFoodEffect(this.m_statusEffectRecord.GetID()) {
    let s: ref<NWBSettings> = NWBGetSettings(GetGameInstance());
    if IsDefined(s) {
      let total: Float = NWBMath.FoodBarTotal(totalTime, NWBFood.ItemSeconds(s, this.m_statusEffectRecord.GetID()));
      wrappedMethod(NWBMath.FoodBarTime(time, total), total);
      return;
    }
  }
  wrappedMethod(time, totalTime);
}

// Buff list in the menu. The same widget shows cooldowns on the HUD
// (COOLDOWNS); those keep their minutes and seconds.
@wrapMethod(SingleCooldownManager)
private final func SetTimeRemaining(time: Float) -> Void {
  wrappedMethod(time);
  if Equals(this.m_type, ECooldownGameControllerMode.COOLDOWNS) {
    return;
  }
  let text: String = NWBMath.TimerText(Cast<Int32>(time));
  if NotEquals(text, "") {
    inkTextRef.SetText(this.m_timeRemaining, text);
  }
}

// The menu's bar is relative to the time left when the row appeared. That can
// be the untrimmed 4 hours, and eating while the menu is open raises the time,
// so the bar follows the same rule as the icon: full = one item's time or more.
@wrapMethod(SingleCooldownManager)
public final func Update(timeLeft: Float, stackCount: Uint32) -> Void {
  if NWBFood.IsFoodEffect(this.m_buffData.buffID) {
    let sys: ref<NetwatchBypassSystem> = NetwatchBypassSystem.Get(GetGameInstance());
    if IsDefined(sys) && IsDefined(sys.GetSettings()) {
      this.m_initialDuration = NWBMath.FoodMenuTotal(
        this.m_initialDuration, timeLeft, NWBFood.ItemSeconds(sys.GetSettings(), this.m_buffData.buffID), sys.FoodActive()
      );
    }
  }
  wrappedMethod(timeLeft, stackCount);
}
