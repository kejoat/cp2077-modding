// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// State of the mod: settings, runtime TweakDB values (loot, prices, quest
// tags), the pickup queue for auto-disassembly and duplicate swaps, and the
// session scan. Nothing is saved: the system has no persistent fields.

module LootAndCrafting

enum LACPendingKind {
  Scrap = 0,
  Swap = 1,
  Progression = 2,
}

public class LACPending {
  public let itemID: ItemID;
  public let time: Float;
  public let silent: Bool;
  public let kind: LACPendingKind;
  public let cls: LACClass;
}

public class LACFlushCallback extends DelayCallback {
  public let system: wref<LACSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Flush();
    }
  }
}

public class LACLearnCallback extends DelayCallback {
  public let system: wref<LACSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.FlushLearnedRecipes();
    }
  }
}

// Mod Settings write of the crafting-screen toggle, 0.5 s after the crafting
// menu closed (one shot, never re-scheduled from itself).
public class LACPersistCallback extends DelayCallback {
  public let system: wref<LACSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.PersistHideLower();
    }
  }
}

// One-shot apply after a change of this mod's own settings (issue #23): the
// listener only marks it, the work runs here.
public class LACApplyCallback extends DelayCallback {
  public let system: wref<LACSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.ApplyChangedSettings();
    }
  }
}

public class LACScanCallback extends DelayCallback {
  public let system: wref<LACSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.SessionScan();
    }
  }
}

public class LACSystem extends ScriptableSystem {
  // Seconds between a loot interaction and an item add that still count as one.
  private let m_lootWindow: Float = 1.0;
  // Pickups of one burst (loot all) are collected this long, then decided together.
  private let m_flushDelay: Float = 0.3;
  // Delay of the session scan after the player is attached (equipment settles first).
  private let m_scanDelay: Float = 5.0;

  private let m_settings: ref<LACSettings>;
  private let m_lastLootTime: Float;
  private let m_queue: array<ref<LACPending>>;
  private let m_flushPending: Bool;
  private let m_scanPending: Bool;
  // Issue #23: last seen values of this mod's own settings, and the one-shot
  // apply that follows a change.
  private let m_lastSnapshot: String;
  private let m_applyPending: Bool;
  private let m_otherScrapper: Bool;
  private let m_c5: ref<LACC5Map>;
  private let m_boosts: ref<LACBoostFixes>;
  // Learn recipes by scrapping: names of one batch, shown once.
  private let m_learnDelay: Float = 0.5;
  private let m_learned: array<String>;
  private let m_learnedMore: Int32;
  private let m_learnPending: Bool;
  private let m_learnable: ref<LACLearnableRecipeIndex>;
  // 0.4.0: generated progression lists, and the last breach "datamine" reward.
  private let m_progression: ref<LACProgressionIndex>;
  private let m_lastBreachTime: Float;
  // Crafting-screen toggle of "Hide lower-quality recipes": the wanted value
  // lives here until the deferred write (another mod's AcceptChanges in the
  // meantime may push the stored value back into m_settings).
  private let m_persistDelay: Float = 0.5;
  private let m_hideWanted: Bool;
  private let m_hideDirty: Bool;
  private let m_persistPending: Bool;
  private let m_persisting: Bool;
  private let m_craftingOpen: Bool;
  // 0.4.14 (issue #102): retries of the deferred write until V stands still
  // (every m_persistDelay, at most m_persistRetryMax times = 10 s).
  private let m_persistRetries: Int32;
  private let m_persistRetryMax: Int32 = 20;
  // 0.4.17 (issue #149): weapon skin picker. The look chosen in the picker
  // waits here for the craft request it belongs to (same recipe, at most
  // m_skinMaxAge seconds of engine time; a refused craft leaves nothing).
  private let m_skins: ref<LACSkinIndex>;
  private let m_skinPending: Bool;
  private let m_skinRecipe: TweakDBID;
  private let m_skinRecord: TweakDBID;
  private let m_skinSetAt: Float;
  private let m_skinMaxAge: Float = 0.5;
  // 0.5.2 (issue #178): crafted looks whose tier is read once more.
  private let m_skinChecks: array<ref<LACSkinCheck>>;
  private let m_skinCheckDelay: Float = 1.0;

  public func OnAttach() {
    this.m_lastLootTime = -1.0;
    this.m_lastBreachTime = -1.0;
    this.m_settings = LACSettings.Create();
    LACDebug(this.m_settings, "loaded v0.6.0 (session start)");
    this.m_otherScrapper = LACOtherScrapperInstalled();
    LACRegisterChangeListener(this);
    this.ApplyTweakValues();
    this.m_lastSnapshot = this.m_settings.Snapshot();
  }

  public func OnDetach() {
    LACUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
  }

  public static func Get(game: GameInstance) -> ref<LACSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"LootAndCrafting.LACSystem") as LACSystem;
  }

  public func GetSettings() -> ref<LACSettings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = LACSettings.Create();
    }
    return this.m_settings;
  }

  // ---- read by the hooks (worker threads, 0.4.4): plain reads only, nothing
  //      created or written ----

  public func HookSettings() -> ref<LACSettings> {
    return this.m_settings;
  }

  // The progression index once the game thread built it (null before).
  public func HookProgression() -> ref<LACProgressionIndex> {
    return this.m_progression;
  }

  public func HookNow() -> Float {
    return this.Now();
  }

  public func IsOtherScrapperInstalled() -> Bool {
    return this.m_otherScrapper;
  }

  private func Now() -> Float {
    return EngineTime.ToFloat(GameInstance.GetTimeSystem(this.GetGameInstance()).GetSimTime());
  }

  public func Debug(msg: String) {
    LACDebug(this.m_settings, msg);
  }

  // Mod Settings calls this synchronously for every mod's save, so it only
  // compares the snapshot of our own values. Nothing of ours changed: return.
  // Otherwise the work runs in a one-shot callback, never in here (issue #23).
  public cb func OnModSettingsChange() -> Void {
    let now: String = this.GetSettings().Snapshot();
    if !LACSnapshotChanged(this.m_lastSnapshot, now) {
      this.Debug("settings saved, none of ours changed: skipped");
      return;
    }
    this.m_lastSnapshot = now;
    this.Debug("settings changed: applying next tick");
    if this.m_applyPending {
      return;
    }
    let delays: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if !IsDefined(delays) {
      return;
    }
    this.m_applyPending = true;
    let cb: ref<LACApplyCallback> = new LACApplyCallback();
    cb.system = this;
    delays.DelayCallback(cb, 0.1, false);
  }

  public func ApplyChangedSettings() {
    this.m_applyPending = false;
    this.ApplyTweakValues();
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    if IsDefined(player) {
      LACApplyQuestTags(this, player);
      this.ScheduleScan(0.5);
    }
  }

  private func ApplyTweakValues() {
    let s: ref<LACSettings> = this.GetSettings();
    if !LACHasTweakXL() {
      LACLog("TweakXL not found: loot, price and quest-tag changes are off");
      return;
    }
    let loot: Bool = LACApplyLoot(s);
    let prices: Int32 = LACApplyPrices(s) + LACApplyBuyPrices(s);
    let boosts: Int32 = this.Boosts().Apply(s);
    this.Debug("tweak values applied: loot changed " + BoolToString(loot) + ", price records changed "
      + IntToString(prices) + ", License to Chrome flats changed " + IntToString(boosts));
  }

  // PlayerPuppet.OnGameAttached, through the hand-over (Hooks.reds, Handoff.reds).
  public func OnPlayerAttached(player: ref<PlayerPuppet>) {
    this.m_lastLootTime = -1.0;
    ArrayClear(this.m_queue);
    ArrayClear(this.m_learned);
    this.m_learnedMore = 0;
    if !LACTextsLoaded() {
      LACLog("texts not found: ArchiveXL or LootAndCrafting.archive (+ .xl) is missing; in-game texts stay English, the settings page shows keys");
    }
    LACApplyQuestTags(this, player);
    this.ScheduleScan(this.m_scanDelay);
  }

  // ----- pickup -----

  public func OnLootInteraction() {
    this.m_lastLootTime = this.Now();
  }

  // 0.4.0: a breach "datamine" reward is being handed out (ProcessLootMinigame).
  public func OnBreachReward() {
    this.m_lastBreachTime = this.Now();
  }

  // Called after vanilla handled the add, through the hand-over (next frame;
  // `time` is the time of the add). Must stay cheap: most adds return after
  // one type lookup.
  public func OnItemAdded(player: ref<PlayerPuppet>, id: ItemID, silent: Bool, time: Float) {
    if !ItemID.IsValid(id) {
      return;
    }
    let s: ref<LACSettings> = this.GetSettings();
    if s.swapQuestPing && ItemID.GetTDBID(id) == LACQuestPingID() {
      this.Enqueue(id, silent, LACPendingKind.Swap, LACClass.None, time);
      return;
    }
    // 0.4.0 fallback: a looted Legendary weapon or a looted / breach quickhack
    // that no loot holder hook saw (decided in Flush, after the loot window).
    if (s.lootTierCap && RPGManager.IsItemWeapon(id))
        || (s.quickhackRecipes && this.Progression().IsPlayerQuickhack(ItemID.GetTDBID(id))) {
      this.Enqueue(id, silent, LACPendingKind.Progression, LACClass.None, time);
    }
    if this.m_otherScrapper {
      return;
    }
    let c: LACClass = LACClassify(RPGManager.GetItemType(id));
    if Equals(c, LACClass.None) || s.MaxFor(c) <= 0 {
      return;
    }
    this.Enqueue(id, silent, LACPendingKind.Scrap, c, time);
  }

  private func Enqueue(id: ItemID, silent: Bool, kind: LACPendingKind, c: LACClass, time: Float) {
    let p: ref<LACPending> = new LACPending();
    p.itemID = id;
    p.time = time;
    p.silent = silent;
    p.kind = kind;
    p.cls = c;
    ArrayPush(this.m_queue, p);
    if !this.m_flushPending {
      this.m_flushPending = true;
      let cb: ref<LACFlushCallback> = new LACFlushCallback();
      cb.system = this;
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_flushDelay, false);
    }
  }

  public func Flush() {
    this.m_flushPending = false;
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    let queue: array<ref<LACPending>> = this.m_queue;
    ArrayClear(this.m_queue);
    if !IsDefined(player) {
      return;
    }
    for p in queue {
      if Equals(p.kind, LACPendingKind.Swap) {
        LACTrySwapQuestPing(this, player, p.itemID);
      } else if Equals(p.kind, LACPendingKind.Progression) {
        this.TryProgression(player, p);
      } else {
        this.TryScrap(player, p);
      }
    }
  }

  // 0.4.0 fallback for adds the loot holder hooks did not see: only within the
  // loot window (or the breach window for quickhacks); item re-resolved here.
  private func TryProgression(player: ref<PlayerPuppet>, p: ref<LACPending>) {
    let data: wref<gameItemData> = GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemData(player, p.itemID);
    if !IsDefined(data) {
      return;
    }
    let s: ref<LACSettings> = this.GetSettings();
    let looted: Bool = LACIsLooted(p.time, this.m_lastLootTime, this.m_lootWindow);
    let breach: Bool = LACIsLooted(p.time, this.m_lastBreachTime, this.m_lootWindow);
    if looted && LACCapLootWeapon(player, data, s, this) {
      return;
    }
    if looted || breach {
      LACSwapQuickhack(player, data, looted && !breach, s, this);
    }
  }

  private func TryScrap(player: ref<PlayerPuppet>, p: ref<LACPending>) {
    let game: GameInstance = this.GetGameInstance();
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
    let data: wref<gameItemData> = ts.GetItemData(player, p.itemID);
    if !IsDefined(data) {
      return; // consumed, merged or moved meanwhile
    }
    let s: ref<LACSettings> = this.GetSettings();
    let f: LACScrapFacts;
    f.otherScrapper = this.m_otherScrapper;
    f.maxQuality = s.MaxFor(p.cls);
    f.tier = LACTierFromStat(data.GetStatValueByType(gamedataStatType.Quality));
    f.silent = p.silent;
    f.purchased = data.HasStatData(gamedataStatType.ItemPurchasedAtVendor);
    f.crafted = RPGManager.IsItemCrafted(data) || LACWeaponUpgrades(data) > 0;
    f.onlyLooted = s.onlyLooted;
    f.looted = LACIsLooted(p.time, this.m_lastLootTime, this.m_lootWindow);
    f.protectedItem = this.IsProtected(player, data, p.itemID);
    f.equipped = RPGManager.IsItemEquipped(player, p.itemID);
    f.favourite = UIScriptableSystem.GetInstance(game).IsItemPlayerFavourite(p.itemID);
    f.broken = RPGManager.IsItemBroken(data);
    f.canDisassemble = RPGManager.CanItemBeDisassembled(game, data);
    if Equals(p.cls, LACClass.Junk) {
      f.keepJunk = s.keepJunk && Equals(RPGManager.GetItemType(p.itemID), gamedataItemType.Gen_Junk);
      f.keepValuable = s.keepValuable;
      f.minValue = s.minSellValue;
    }
    let v: LACVerdict = LACDecide(f);
    if Equals(v, LACVerdict.Scrap) && f.keepValuable {
      // 0.5.1: the price is only asked for an item that would be scrapped. Per piece, as the inventory shows it.
      f.sellValue = RPGManager.CalculateSellPrice(game, player, p.itemID);
      f.valueKnown = true;
      v = LACDecide(f);
    }
    this.Debug("pickup " + LACItemName(p.itemID) + " tier " + IntToString(f.tier) + ": " + LACVerdictName(v)
      + (f.valueKnown ? " (sell value " + IntToString(f.sellValue) + ", limit " + IntToString(f.minValue) + ")" : ""));
    if NotEquals(v, LACVerdict.Scrap) {
      return;
    }
    let qty: Int32 = ts.GetItemQuantity(player, p.itemID);
    if qty <= 0 {
      return;
    }
    let name: String = UIItemsHelper.GetItemName(TweakDBInterface.GetItemRecord(ItemID.GetTDBID(p.itemID)), data);
    ItemActionsHelper.DisassembleItem(player, p.itemID, qty);
    if s.logScrapped {
      GameInstance.GetActivityLogSystem(game).AddLog(LACScrappedText(name));
    }
  }

  private func IsProtected(player: ref<PlayerPuppet>, data: wref<gameItemData>, id: ItemID) -> Bool {
    if data.HasTag(n"Quest") || data.HasTag(n"UnequipBlocked") || data.HasTag(n"IconicWeapon")
      || data.HasTag(n"DeprecatedIconic") || data.HasTag(n"Recipe") || data.HasTag(n"HideInUI")
      || data.HasTag(n"IgnoreInventory") || data.HasTag(n"TakeAndEquip") || data.HasTag(n"PermanentFood")
      || data.HasTag(n"PermanentHealthFood") || data.HasTag(n"PermanentStaminaFood")
      || data.HasTag(n"PermanentMemoryFood") || data.HasTag(n"CyberpsychoWeapon") {
      return true;
    }
    if RPGManager.IsItemIconic(data) || Equals(RPGManager.GetItemDataQuality(data), gamedataQuality.Iconic) {
      return true;
    }
    let rec: TweakDBID = ItemID.GetTDBID(id);
    let deny: array<TweakDBID> = LACScrapDenyList();
    if ArrayContains(deny, rec) {
      return true;
    }
    if Equals(RPGManager.GetItemCategory(id), gamedataItemCategory.Cyberware) {
      // A cyberware whose boosted copy is installed counts as installed, and
      // a boosted copy itself belongs to the perk mechanism.
      if EquipmentSystem.GetData(player).IsSideUpgradeEquipped(id) {
        return true;
      }
      if this.C5().IsSideVariant(rec) {
        return true;
      }
    }
    return false;
  }

  // ----- session scan: duplicate swaps and stray boosted copies -----

  public func ScheduleScan(delay: Float) {
    if this.m_scanPending {
      return;
    }
    this.m_scanPending = true;
    let cb: ref<LACScanCallback> = new LACScanCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
  }

  public func SessionScan() {
    this.m_scanPending = false;
    let player: ref<PlayerPuppet> = GetPlayer(this.GetGameInstance());
    if !IsDefined(player) {
      return;
    }
    let s: ref<LACSettings> = this.GetSettings();
    // 0.4.4: the breach-bonus hook (a worker-thread hook) only reads the
    // progression index; it is built here on the game thread at the latest.
    if s.quickhackRecipes {
      this.Progression();
    }
    // Facts are certainly restored by now; re-check the quest tags.
    LACApplyQuestTags(this, player);
    let rehidden: Int32 = LACHideDeprecatedCheatRecipes(this.GetGameInstance());
    if rehidden > 0 {
      this.Debug("cheat cleanup: " + IntToString(rehidden) + " deprecated recipes hidden again");
    }
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
    let list: array<wref<gameItemData>>;
    ts.GetItemList(player, list);
    let ids: array<ItemID>;
    for d in list {
      if IsDefined(d) {
        ArrayPush(ids, d.GetID());
      }
    }
    let swapped: Int32 = 0;
    let normalized: Int32 = 0;
    for id in ids {
      let rec: TweakDBID = ItemID.GetTDBID(id);
      if s.swapQuestPing && rec == LACQuestPingID() {
        if LACTrySwapQuestPing(this, player, id) {
          swapped += 1;
        }
      } else if s.swapCoronation && rec == LACQuestCoronationID() {
        if LACTrySwapCoronation(this, player, id) {
          swapped += 1;
        }
      } else if s.cleanStrayBoosted && this.C5().IsSideVariant(rec) {
        if LACNormalizeSkeleton(this, player, id) {
          normalized += 1;
        }
      }
    }
    this.Debug("session scan: " + IntToString(ArraySize(ids)) + " items, " + IntToString(swapped) + " swapped, "
      + IntToString(normalized) + " normalized");
  }

  // ----- crafting screen toggle: in memory at once, Mod Settings deferred -----

  public func OnCraftingMenuOpened() {
    this.m_craftingOpen = true;
  }

  // Flips "Hide lower-quality recipes" in memory only (called from the button's
  // click callback: no settings write here). Returns the new value.
  public func FlipHideLower() -> Bool {
    let s: ref<LACSettings> = this.GetSettings();
    s.hideLowerRecipes = !s.hideLowerRecipes;
    this.m_hideWanted = s.hideLowerRecipes;
    this.m_hideDirty = true;
    this.Debug("crafting toggle: hide lower-quality recipes " + BoolToString(s.hideLowerRecipes) + " (saved after the menu closes)");
    return s.hideLowerRecipes;
  }

  // Called from the crafting menu's OnUninitialize: only schedules the write.
  public func OnCraftingMenuClosed() {
    this.m_craftingOpen = false;
    this.ClearPendingSkin();
    this.m_persistRetries = 0;
    if !this.m_hideDirty || this.m_persistPending {
      return;
    }
    this.SchedulePersist();
  }

  private func SchedulePersist() {
    let delays: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if !IsDefined(delays) {
      return; // stays in memory; the next close tries again
    }
    this.m_persistPending = true;
    let cb: ref<LACPersistCallback> = new LACPersistCallback();
    cb.system = this;
    delays.DelayCallback(cb, this.m_persistDelay, false);
  }

  public func PersistHideLower() {
    this.m_persistPending = false;
    let step: LACPersistStep = LACPersistStepFor(this.m_hideDirty, this.m_craftingOpen, this.m_persisting);
    if NotEquals(step, LACPersistStep.Write) {
      return; // Nothing to do, or the crafting menu is open again: its close schedules anew
    }
    // 0.4.14 (issue #102): never write when V moves (AcceptChanges re-runs the
    // key bindings and cut the sprint); retried, bounded.
    if !this.PlayerStill() {
      if this.m_persistRetries < this.m_persistRetryMax {
        this.m_persistRetries += 1;
        this.SchedulePersist();
      } else {
        this.m_persistRetries = 0;
        this.Debug("crafting toggle not saved yet (V kept moving); the next crafting menu close tries again");
      }
      return;
    }
    this.m_persistRetries = 0;
    this.m_persisting = true;
    this.m_hideDirty = false;
    let s: ref<LACSettings> = this.GetSettings();
    s.hideLowerRecipes = this.m_hideWanted;
    let result: Int32 = LACStoreHideLower(this.m_hideWanted);
    s.hideLowerRecipes = this.m_hideWanted;
    this.m_persisting = false;
    this.Debug("crafting toggle saved: " + BoolToString(this.m_hideWanted) + (result == 2 ? " (written)" : result == 1 ? " (already stored)" : " (session only, Mod Settings not found)"));
  }

  // 0.4.14 (issue #102): V stands still on foot, outside combat (player state
  // machine blackboard). No player or blackboard: not still.
  private func PlayerStill() -> Bool {
    let player: ref<PlayerPuppet> = GameInstance.GetPlayerSystem(this.GetGameInstance()).GetLocalPlayerMainGameObject() as PlayerPuppet;
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return false;
    }
    let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return LACWriteAllowed(psm.GetInt(d.Locomotion), psm.GetBool(d.IsMovingHorizontally),
      psm.GetBool(d.MountedToVehicle), player.IsInCombat());
  }

  // ----- learn recipes by scrapping -----

  public func LearnableRecipes() -> ref<LACLearnableRecipeIndex> {
    if !IsDefined(this.m_learnable) {
      this.m_learnable = LACLearnableRecipeIndex.Build();
      this.Debug("learnable recipe index: " + IntToString(this.m_learnable.Size()) + " records");
    }
    return this.m_learnable;
  }

  // Collects the names of one batch: the first learn starts a short window,
  // later learns join it, and one message lists them when it ends.
  public func NoteLearnedRecipe(label: String) {
    if ArraySize(this.m_learned) < LACLearnMessageNames() {
      ArrayPush(this.m_learned, label);
    } else {
      this.m_learnedMore += 1;
    }
    if !this.m_learnPending {
      this.m_learnPending = true;
      let cb: ref<LACLearnCallback> = new LACLearnCallback();
      cb.system = this;
      GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_learnDelay, false);
    }
  }

  public func FlushLearnedRecipes() {
    this.m_learnPending = false;
    let msg: String = LACLearnMessage(this.m_learned, this.m_learnedMore);
    ArrayClear(this.m_learned);
    this.m_learnedMore = 0;
    if StrLen(msg) == 0 {
      return;
    }
    let note: SimpleScreenMessage;
    note.isShown = true;
    note.duration = 5.0;
    note.message = msg;
    note.type = SimpleMessageType.Neutral;
    GameInstance.GetBlackboardSystem(this.GetGameInstance()).Get(GetAllBlackboardDefs().UI_Notifications)
      .SetVariant(GetAllBlackboardDefs().UI_Notifications.WarningMessage, ToVariant(note), true);
    this.Debug(msg);
  }

  public func Progression() -> ref<LACProgressionIndex> {
    if !IsDefined(this.m_progression) {
      this.m_progression = LACProgressionIndex.Build();
    }
    return this.m_progression;
  }

  // ---- weapon skin picker (0.4.17, issue #149) ----

  public func Skins() -> ref<LACSkinIndex> {
    if !IsDefined(this.m_skins) {
      this.m_skins = LACSkinIndex.Build();
    }
    return this.m_skins;
  }

  public func EngineNow() -> Float {
    return EngineTime.ToFloat(GameInstance.GetEngineTime(this.GetGameInstance()));
  }

  // The picker chose a look for the next craft of this recipe.
  public func SetPendingSkin(recipe: TweakDBID, record: TweakDBID) {
    this.m_skinPending = true;
    this.m_skinRecipe = recipe;
    this.m_skinRecord = record;
    this.m_skinSetAt = this.EngineNow();
  }

  public func ClearPendingSkin() {
    this.m_skinPending = false;
    this.m_skinRecipe = TDBID.None();
    this.m_skinRecord = TDBID.None();
  }

  // The chosen look for a craft of this recipe now, or TDBID.None(). Always
  // clears the stored choice, so it is used at most once.
  public func TakePendingSkin(recipe: TweakDBID) -> TweakDBID {
    let out: TweakDBID = TDBID.None();
    if LACPendingSkinValid(this.m_skinPending, this.m_skinRecipe == recipe, this.m_skinSetAt, this.EngineNow(), this.m_skinMaxAge) {
      out = this.m_skinRecord;
    } else {
      if this.m_skinPending {
        this.Debug("skin picker: stored look dropped (other recipe or too old)");
      }
    }
    this.ClearPendingSkin();
    return out;
  }

  public func ScheduleSkinCheck(check: ref<LACSkinCheck>) {
    ArrayPush(this.m_skinChecks, check);
    let cb: ref<LACSkinCheckCallback> = new LACSkinCheckCallback();
    cb.game = this.GetGameInstance();
    cb.check = check;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, this.m_skinCheckDelay, false);
  }

  // The weapon was upgraded before its check.
  public func ForgetSkinCheck(id: ItemID) {
    let i: Int32 = ArraySize(this.m_skinChecks) - 1;
    while i >= 0 {
      if this.m_skinChecks[i].itemID == id {
        ArrayErase(this.m_skinChecks, i);
      }
      i -= 1;
    }
  }

  // Never a tier other than the recipe's: corrected, or else the recipe's own
  // look. A weapon the player no longer has is left alone.
  public func RunSkinCheck(check: ref<LACSkinCheck>) {
    if !IsDefined(check) || !ArrayContains(this.m_skinChecks, check) {
      return;
    }
    ArrayRemove(this.m_skinChecks, check);
    let game: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = GetPlayer(game);
    if !IsDefined(player) {
      return;
    }
    let data: wref<gameItemData> = GameInstance.GetTransactionSystem(game).GetItemData(player, check.itemID);
    let line: String = "skin picker check: " + check.trace + "; later: " + LACLookState(data);
    if !IsDefined(data) || LACHasTierRank(data, check.rank) {
      this.Debug(line);
      return;
    }
    LACForceWeaponTier(player, data, check.rank);
    if LACHasTierRank(data, check.rank) {
      LACLog(line + "; corrected: " + LACLookState(data));
      return;
    }
    line += "; correction failed: " + LACLookState(data);
    let crafting: ref<CraftingSystem> = CraftingSystem.GetInstance(game);
    let replaced: Bool = IsDefined(crafting) && crafting.LACReplaceByRecipeLook(player, check.itemID, check.recipe);
    LACLog(line + (replaced ? "; replaced by the recipe's own look" : "; could not be replaced"));
  }

  public func Boosts() -> ref<LACBoostFixes> {
    if !IsDefined(this.m_boosts) {
      this.m_boosts = new LACBoostFixes();
    }
    return this.m_boosts;
  }

  public func C5() -> ref<LACC5Map> {
    if !IsDefined(this.m_c5) {
      this.m_c5 = LACC5Map.Build();
    }
    return this.m_c5;
  }
}

// Settings for static contexts (UI hooks without a system reference).
public func LACSettingsNow() -> ref<LACSettings> {
  let sys: ref<LACSystem> = LACSystem.Get(GetGameInstance());
  if !IsDefined(sys) {
    return null;
  }
  return sys.GetSettings();
}
