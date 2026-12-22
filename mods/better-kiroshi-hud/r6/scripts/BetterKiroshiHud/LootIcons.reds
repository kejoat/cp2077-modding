// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// World loot icons (IconsModule + GameplayMappinController).
//
// In vanilla, IconsModule.Process turns a loot actor's mappin ON during
// scanning (ActiveMode.FOCUS), during the 4 s pulse (IsPulseActive), when
// revealed/tagged/looked at, or in ActiveMode.SEMI while inside the entity's
// QualityRange_* interaction sphere (5 m Common, 15 m Uncommon/Rare, 25 m
// Epic/Legendary/Iconic/Quest). Outside those spheres, IconsModule disables
// the mappin and GameplayRoleComponent hides it.
//
// Here:
// 1. When "Always show loot icons" is on, IconsModule.Process keeps
//    iconsInstruction ON for lootable objects (containers, loot bags, dropped
//    items, shard cases, defeated puppets with loot; never clues or living
//    NPCs). HighlightModule is untouched, so objects do not glow outside
//    scanning. Walls, cutscenes, menus, braindance and photo mode still hide
//    mappins natively.
// 2. GameplayMappinController.UpdateVisibility enforces the three per-tier
//    distance sliders (Common / Uncommon-Rare / Epic+-Quest) on world loot
//    mappins both outside and during scanning, applying changes on the next
//    frame.
// 3. The five async loot-quality evaluation tasks (containers, loot bags,
//    dropped items, puppets, and attached ItemObjects) do not request a HUD
//    refresh in vanilla; wrapping them triggers a refresh when loot state or
//    quality changes while "Always show loot icons" is on so newly populated
//    containers, drops and corpses get their up-to-date icon at once.

module BetterKiroshiHud

// Any optics cyberware installed in EquipmentArea.EyesCW (excluding Phantom
// Liberty's MaskCW faceplate, which shares EyesCW). HasCybereye is not used
// because player_base_stats.tweak sets it to 1 even before Vik installs V's
// first Kiroshi optics.
func BKHCheckOpticsInstalled(game: GameInstance) -> Bool {
  if !GameInstance.IsValid(game) {
    return false;
  }
  let player: ref<GameObject> = GetPlayer(game);
  if !IsDefined(player) {
    return false;
  }
  let items: array<ItemID> = EquipmentSystem.GetItemsInArea(player, gamedataEquipmentArea.EyesCW);
  let i: Int32 = 0;
  while i < ArraySize(items) {
    if ItemID.IsValid(items[i]) {
      let cwType: CName = TweakDBInterface.GetCName(ItemID.GetTDBID(items[i]) + t".cyberwareType", n"");
      let rec: wref<Item_Record> = RPGManager.GetItemRecord(items[i]);
      let isMask: Bool = Equals(cwType, n"CWMask") || (IsDefined(rec) && rec.TagsContains(n"MaskCW"));
      if !isMask {
        return true;
      }
    }
    i += 1;
  }
  return false;
}

@wrapMethod(EquipmentSystemPlayerData)
private final func EquipItem(itemID: ItemID, slotIndex: Int32, opt blockActiveSlotsUpdate: Bool, opt forceEquipWeapon: Bool) -> Void {
  wrappedMethod(itemID, slotIndex, blockActiveSlotsUpdate, forceEquipWeapon);
  if IsDefined(this.m_owner) && this.m_owner.IsPlayer() && ItemID.IsValid(itemID) {
    if Equals(EquipmentSystem.GetEquipAreaType(itemID), gamedataEquipmentArea.EyesCW) {
      let sys: ref<BKHSystem> = BKHSystem.Get(this.m_owner.GetGame());
      if IsDefined(sys) {
        sys.RefreshOpticsState(true);
      }
    }
  }
}

@wrapMethod(EquipmentSystemPlayerData)
private final func UnequipItem(equipAreaIndex: Int32, slotIndex: Int32, opt forceRemove: Bool) -> Void {
  let isEyes: Bool = IsDefined(this.m_owner) && this.m_owner.IsPlayer()
    && equipAreaIndex == this.GetEquipAreaIndex(gamedataEquipmentArea.EyesCW);
  wrappedMethod(equipAreaIndex, slotIndex, forceRemove);
  if isEyes {
    let sys: ref<BKHSystem> = BKHSystem.Get(this.m_owner.GetGame());
    if IsDefined(sys) {
      sys.RefreshOpticsState(true);
    }
  }
}

@addMethod(HUDManager)
public final func BKHRefreshHUD() -> Void {
  this.RefreshHUD();
}

public class BKHPostAttachRefresh extends DelayCallback {
  public func Call() {
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return;
    }
    let sys: ref<BKHSystem> = BKHSystem.Get(game);
    if !IsDefined(sys) {
      return;
    }
    let hasOptics: Bool = sys.RefreshOpticsState(false);
    let s: ref<BKHSettings> = sys.GetSettings();
    if !IsDefined(s) || !s.alwaysShowLootIcons || !hasOptics {
      return;
    }
    let hud: ref<HUDManager> = GameInstance.GetScriptableSystemsContainer(game).Get(n"HUDManager") as HUDManager;
    if IsDefined(hud) {
      hud.BKHRefreshHUD();
      BKHDebug(s, "loot icons: post-attach HUDManager refresh");
    }
  }
}

@wrapMethod(HUDManager)
private final func PlayerAttachedCallback(playerPuppet: ref<GameObject>) -> Void {
  wrappedMethod(playerPuppet);
  let game: GameInstance = this.GetGameInstance();
  if GameInstance.IsValid(game) {
    let cb: ref<BKHPostAttachRefresh> = new BKHPostAttachRefresh();
    GameInstance.GetDelaySystem(game).DelayCallback(cb, 0.5, false);
  }
}

@addMethod(gameItemDropObject)
public final func BKHRequestHUDRefresh() -> Void {
  this.RequestHUDRefresh();
}

func BKHIsLootActor(game: GameInstance, actor: ref<HUDActor>) -> Bool {
  if !IsDefined(actor) || actor.IsGrouppedClue() {
    return false;
  }
  let actorType: HUDActorType = actor.GetType();
  if NotEquals(actorType, HUDActorType.GAME_OBJECT)
    && NotEquals(actorType, HUDActorType.ITEM)
    && NotEquals(actorType, HUDActorType.PUPPET) {
    return false;
  }
  let obj: ref<GameObject> = GameInstance.FindEntityByID(game, actor.GetEntityID()) as GameObject;
  if !IsDefined(obj) || !obj.IsContainer() || obj.IsAnyClueEnabled() {
    return false;
  }
  let puppet: ref<ScriptedPuppet> = obj as ScriptedPuppet;
  if IsDefined(puppet) && puppet.IsActive() {
    return false;
  }
  return true;
}

func BKHGetLootMaxRange(s: ref<BKHSettings>, data: ref<GameplayRoleMappinData>) -> Float {
  if data.m_isQuest || data.m_isIconic {
    return s.lootRangeHigh;
  }
  switch data.m_quality {
    case gamedataQuality.Epic:
    case gamedataQuality.Legendary:
    case gamedataQuality.Iconic:
      return s.lootRangeHigh;
    case gamedataQuality.Uncommon:
    case gamedataQuality.Rare:
      return s.lootRangeMedium;
    default:
      return s.lootRangeCommon;
  }
}

@wrapMethod(IconsModule)
protected func Process(out task: HUDJob, mode: ActiveMode) -> Void {
  wrappedMethod(task, mode);
  if !IsDefined(task.actor) || !IsDefined(this.m_hud) {
    return;
  }
  let instruction: ref<IconsInstance> = task.instruction.iconsInstruction;
  if !IsDefined(instruction) || Equals(instruction.GetState(), InstanceState.ON) {
    return;
  }
  let game: GameInstance = GetGameInstance();
  if !GameInstance.IsValid(game) {
    return;
  }
  let sys: ref<BKHSystem> = BKHSystem.Get(game);
  if !IsDefined(sys) || !sys.HasOptics() {
    return;
  }
  let s: ref<BKHSettings> = sys.GetSettings();
  if !IsDefined(s) || !s.alwaysShowLootIcons {
    return;
  }
  if BKHIsLootActor(game, task.actor) {
    instruction.SetState(InstanceState.ON, this.DuplicateLastInstance(task.actor));
    instruction.SetContext(
      this.IsActorLookedAt(task.actor),
      task.actor.IsRevealed(),
      task.actor.IsIconForcedVisibileThroughWalls()
    );
    if s.debugLog && sys.CanLogLootTransition() {
      let obj: ref<GameObject> = GameInstance.FindEntityByID(game, task.actor.GetEntityID()) as GameObject;
      let cls: String = IsDefined(obj) ? NameToString(obj.GetClassName()) : "?";
      let q: String = IsDefined(obj) ? ToString(obj.GetLootQuality()) : "?";
      BKHLog("loot forced ON: class=" + cls + " quality=" + q + " mode=" + ToString(mode));
    }
  }
}

@addField(GameplayMappinController)
private let m_bkhSystem: wref<BKHSystem>;

@addField(GameplayMappinController)
private let m_bkhRangeHidden: Bool;

@addField(GameplayMappinController)
private let m_bkhLoggedSeen: Bool;

@addMethod(GameplayMappinController)
private final func BKHGetSystem() -> ref<BKHSystem> {
  let sys: ref<BKHSystem> = this.m_bkhSystem;
  if !IsDefined(sys) {
    let game: GameInstance = GetGameInstance();
    if !GameInstance.IsValid(game) {
      return null;
    }
    sys = BKHSystem.Get(game);
    if IsDefined(sys) {
      this.m_bkhSystem = sys;
    }
  }
  return sys;
}

@addMethod(GameplayMappinController)
private final func BKHIsLootMappin() -> Bool {
  if !IsDefined(this.m_mappin) {
    return false;
  }
  let variant: gamedataMappinVariant = this.m_mappin.GetVariant();
  return Equals(variant, gamedataMappinVariant.LootVariant)
    || Equals(variant, gamedataMappinVariant.EffectLootVariant);
}

@wrapMethod(GameplayMappinController)
private func UpdateVisibilityThroughWalls() -> Void {
  if this.BKHIsLootMappin() && IsDefined(this.m_runtimeMappin) {
    let sys: ref<BKHSystem> = this.BKHGetSystem();
    let s: ref<BKHSettings> = IsDefined(sys) ? sys.GetSettings() : null;
    if IsDefined(s) && sys.HasOptics() && s.lootIconsThroughWalls {
      if !this.m_isVisibleThroughWalls {
        this.m_runtimeMappin.EnableVisibilityThroughWalls(true);
        this.m_isVisibleThroughWalls = true;
      }
      return;
    }
  }
  wrappedMethod();
}

@wrapMethod(GameplayMappinController)
private func UpdateVisibility() -> Void {
  wrappedMethod();
  if !this.BKHIsLootMappin() {
    return;
  }
  let data: ref<GameplayRoleMappinData> = this.GetVisualData();
  if !IsDefined(data) || data.m_isTagged {
    return;
  }
  let sys: ref<BKHSystem> = this.BKHGetSystem();
  if !IsDefined(sys) || !sys.HasOptics() {
    return;
  }
  let s: ref<BKHSettings> = sys.GetSettings();
  if !IsDefined(s) {
    return;
  }
  let mappinVisible: Bool = this.m_mappin.IsVisible();
  let maxRange: Float = BKHGetLootMaxRange(s, data);
  let dist: Float = this.GetDistanceToPlayer();
  let hideByRange: Bool = dist > maxRange;
  if mappinVisible && hideByRange {
    this.SetRootVisible(false);
  }
  if !this.m_bkhLoggedSeen || NotEquals(hideByRange, this.m_bkhRangeHidden) {
    this.m_bkhLoggedSeen = true;
    this.m_bkhRangeHidden = hideByRange;
    if s.debugLog && sys.CanLogLootTransition() {
      BKHLog("loot icon: quality=" + ToString(data.m_quality)
        + " quest=" + ToString(data.m_isQuest)
        + " iconic=" + ToString(data.m_isIconic)
        + " dist=" + FloatToString(dist)
        + " max=" + FloatToString(maxRange)
        + " nativeVis=" + ToString(mappinVisible)
        + " rangeHidden=" + ToString(hideByRange));
    }
  }
}

func BKHAlwaysShowLootOn(game: GameInstance) -> Bool {
  if !GameInstance.IsValid(game) {
    return false;
  }
  let sys: ref<BKHSystem> = BKHSystem.Get(game);
  if !IsDefined(sys) || !sys.HasOptics() {
    return false;
  }
  let s: ref<BKHSettings> = sys.GetSettings();
  return IsDefined(s) && s.alwaysShowLootIcons;
}

@wrapMethod(gameLootContainerBase)
protected func EvaluateLootQualityTask(data: ref<ScriptTaskData>) -> Void {
  wrappedMethod(data);
  if BKHAlwaysShowLootOn(this.GetGame()) && this.IsContainer() {
    this.RequestHUDRefresh();
  }
}

@wrapMethod(gameLootBag)
protected func EvaluateLootQualityTask(data: ref<ScriptTaskData>) -> Void {
  wrappedMethod(data);
  if BKHAlwaysShowLootOn(this.GetGame()) && this.IsContainer() {
    this.RequestHUDRefresh();
  }
}

@wrapMethod(gameItemDropObject)
protected func EvaluateLootQualityTask(data: ref<ScriptTaskData>) -> Void {
  wrappedMethod(data);
  if BKHAlwaysShowLootOn(this.GetGame()) && this.IsContainer() {
    this.RequestHUDRefresh();
  }
}

@wrapMethod(ScriptedPuppet)
protected func EvaluateLootQualityTask(data: ref<ScriptTaskData>) -> Void {
  wrappedMethod(data);
  if BKHAlwaysShowLootOn(this.GetGame()) && this.IsContainer() && !this.IsActive() {
    this.RequestHUDRefresh();
  }
}

@addMethod(ItemObject)
private final func BKHNotifyDropIfLoot() -> Void {
  if !this.IsConnectedWithDrop() || !this.IsContainer() || !BKHAlwaysShowLootOn(this.GetGame()) {
    return;
  }
  let drop: ref<gameItemDropObject> = this.GetConnectedItemDrop();
  if IsDefined(drop) {
    drop.BKHRequestHUDRefresh();
  }
}

@wrapMethod(ItemObject)
protected func EvaluateLootQualityTask(data: ref<ScriptTaskData>) -> Void {
  wrappedMethod(data);
  this.BKHNotifyDropIfLoot();
}

@wrapMethod(ItemObject)
protected cb func OnEvaluateLootQuality(evt: ref<gameEvaluateLootQualityEvent>) -> Bool {
  let res: Bool = wrappedMethod(evt);
  this.BKHNotifyDropIfLoot();
  return res;
}
