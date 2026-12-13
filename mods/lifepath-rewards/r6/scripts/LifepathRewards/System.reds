// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The reward system: fact listeners for the story moments, the catch-up check
// on load, the grants and the on-screen messages. All per-save state lives in
// mod-owned facts (lpr_*), so nothing custom is written into saves and removing
// the mod leaves saves intact.

module LifepathRewards

public class LPRProcessCallback extends DelayCallback {
  public let system: wref<RewardSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.Process();
    }
  }
}

public class LPRMessageCallback extends DelayCallback {
  public let system: wref<RewardSystem>;

  public func Call() {
    if IsDefined(this.system) {
      this.system.FlushMessages();
    }
  }
}

public class RewardSystem extends ScriptableSystem {
  // Delay after a trigger or a load before rewards are processed (real time).
  private let m_processDelay: Float = 2.0;
  // Retry interval while V is not available (Johnny, loading, on a vehicle).
  private let m_retryDelay: Float = 10.0;
  // Interval of the message queue; one message per tick.
  private let m_messageDelay: Float = 4.5;
  // Give up waiting for a scene to end after this many message ticks.
  private let m_messageMaxWaits: Int32 = 80;

  private let m_settings: ref<Settings>;
  private let m_listening: Bool;
  private let m_listenFacts: array<CName>;
  private let m_listenIds: array<Uint32>;
  private let m_processPending: Bool;
  private let m_messages: array<String>;
  private let m_messagePending: Bool;
  private let m_messageWaits: Int32;

  public func OnAttach() {
    this.m_settings = Settings.Create();
    LPRDebug(this.m_settings, "loaded v0.1.2 (session start)");
  }

  public func OnDetach() {
    this.StopListening();
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
  }

  public static func Get(game: GameInstance) -> ref<RewardSystem> {
    return GameInstance.GetScriptableSystemsContainer(game).Get(n"LifepathRewards.RewardSystem") as RewardSystem;
  }

  public func GetSettings() -> ref<Settings> {
    if !IsDefined(this.m_settings) {
      this.m_settings = Settings.Create();
    }
    return this.m_settings;
  }

  private func Debug(msg: String) {
    LPRDebug(this.GetSettings(), msg);
  }

  // ---- lifecycle ----

  // Called by the PlayerPuppet hook on every load and player (re)spawn,
  // through the hand-over (Hooks.reds).
  public func OnPlayerAttached() {
    this.StartListening();
    this.ScheduleProcess(this.m_processDelay);
  }

  private func StartListening() {
    if this.m_listening {
      return;
    }
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(this.GetGameInstance());
    if !IsDefined(qs) {
      return;
    }
    let rewards: array<LPRReward> = LPRAllRewards();
    for r in rewards {
      let facts: array<CName> = LPRTriggerFacts(r);
      for fact in facts {
        if !ArrayContains(this.m_listenFacts, fact) {
          ArrayPush(this.m_listenFacts, fact);
          ArrayPush(this.m_listenIds, qs.RegisterListener(fact, this, n"OnTriggerFact"));
        }
      }
    }
    this.m_listening = true;
    this.Debug("listening to " + IntToString(ArraySize(this.m_listenFacts)) + " facts");
  }

  private func StopListening() {
    if !this.m_listening {
      return;
    }
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(this.GetGameInstance());
    if IsDefined(qs) {
      let i: Int32 = 0;
      while i < ArraySize(this.m_listenFacts) {
        qs.UnregisterListener(this.m_listenFacts[i], this.m_listenIds[i]);
        i += 1;
      }
    }
    ArrayClear(this.m_listenFacts);
    ArrayClear(this.m_listenIds);
    this.m_listening = false;
  }

  // Fact listener (QuestsSystem.RegisterListener). Quest facts can change on
  // any thread: only the value is checked here, the rewards are checked in
  // the hand-over callback (OnTrigger, next frame).
  public func OnTriggerFact(value: Int32) {
    if value > 0 {
      LPRHand(this.GetGameInstance(), LPRHandOp.TriggerFact);
    }
  }

  // The callback does not say which fact changed, so every reward is
  // checked; that is cheap.
  public func OnTrigger() {
    let s: ref<Settings> = this.GetSettings();
    let lifepath: gamedataLifePath = this.GetLifePath();
    let rewards: array<LPRReward> = LPRAllRewards();
    for r in rewards {
      let applies: Bool = LPRApplies(s.enabled, s.IsRewardEnabled(r), lifepath, LPROwner(r));
      let factValue: Int32 = this.TriggerValue(r);
      let marker: Int32 = this.GetFact(LPRMarkerFact(r));
      if LPRShouldMarkDue(applies, factValue, marker) {
        this.SetFact(LPRMarkerFact(r), LPRMarkerDue());
        this.Debug("trigger: " + LPRRewardLabel(r) + " is due");
      }
    }
    this.ScheduleProcess(this.m_processDelay);
  }

  private func ScheduleProcess(delay: Float) {
    if this.m_processPending {
      return;
    }
    let cb: ref<LPRProcessCallback> = new LPRProcessCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
    this.m_processPending = true;
  }

  // ---- processing ----

  public func Process() {
    this.m_processPending = false;
    let s: ref<Settings> = this.GetSettings();
    if !s.enabled {
      return;
    }
    let player: ref<PlayerPuppet> = this.GetV();
    if !IsDefined(player) {
      this.Debug("V not available, retry later");
      this.ScheduleProcess(this.m_retryDelay);
      return;
    }
    let lifepath: gamedataLifePath = this.GetLifePath();
    if Equals(lifepath, gamedataLifePath.Invalid) {
      this.ScheduleProcess(this.m_retryDelay);
      return;
    }
    let rewards: array<LPRReward> = LPRAllRewards();
    for r in rewards {
      let applies: Bool = LPRApplies(s.enabled, s.IsRewardEnabled(r), lifepath, LPROwner(r));
      let factValue: Int32 = this.TriggerValue(r);
      let marker: Int32 = this.GetFact(LPRMarkerFact(r));
      let step: LPRStep = LPRDecide(applies, factValue > 0, marker, s.catchUp);
      this.Debug(LPRRewardLabel(r) + ": applies=" + BoolToString(applies) + " trigger=" + IntToString(factValue)
        + " marker=" + IntToString(marker) + " -> " + (Equals(step, LPRStep.Grant) ? "grant" : "wait"));
      if Equals(step, LPRStep.Grant) {
        this.Grant(r, player, lifepath);
      }
    }
  }

  private func Grant(r: LPRReward, player: ref<PlayerPuppet>, lifepath: gamedataLifePath) {
    switch r {
      case LPRReward.TunedArch:
        this.GrantTunedArch(player);
        break;
      case LPRReward.Galena:
        this.GrantGalena();
        break;
      case LPRReward.Jacket:
        this.GrantJacket(player);
        break;
      case LPRReward.Outfits:
        this.GrantOutfits(player, lifepath);
        break;
      case LPRReward.Stickers:
        this.GrantStickers();
        break;
      case LPRReward.Apparition:
        this.GrantApparition(player);
        break;
      default:
    }
  }

  private func GrantTunedArch(player: ref<PlayerPuppet>) {
    let game: GameInstance = this.GetGameInstance();
    let vs: ref<VehicleSystem> = GameInstance.GetVehicleSystem(game);
    let tunedOwned: Bool = vs.IsVehiclePlayerUnlocked(LPRTunedArchId());
    let normalOwned: Bool = vs.IsVehiclePlayerUnlocked(LPRNormalArchId());
    let heroesDone: Bool = this.GetFact(n"sq018_done") > 0;
    let checkPassed: Bool = false;
    if !tunedOwned {
      checkPassed = this.TechCheck(player);
    }
    let action: LPRArchAction = LPRArchDecide(tunedOwned, normalOwned, heroesDone, checkPassed);
    this.Debug("tuned_arch: tunedOwned=" + BoolToString(tunedOwned) + " normalOwned=" + BoolToString(normalOwned)
      + " heroesDone=" + BoolToString(heroesDone) + " check=" + BoolToString(checkPassed) + " -> "
      + IntToString(EnumInt(action)));
    switch action {
      case LPRArchAction.AlreadyOwned:
        this.SetFact(LPRMarkerFact(LPRReward.TunedArch), LPRMarkerDeclined());
        break;
      case LPRArchAction.CheckFailed:
        this.SetFact(LPRMarkerFact(LPRReward.TunedArch), LPRMarkerDeclined());
        break;
      case LPRArchAction.SetFact:
        // Heroes reads this vanilla fact on both of its paths and hands out
        // the tuned bike instead of the normal one.
        this.SetFact(n"q003_jackie_motorcycle_upgraded", 1);
        this.SetFact(LPRMarkerFact(LPRReward.TunedArch), LPRMarkerGranted());
        this.QueueMessage("Lifepath reward: Tech check passed. You tuned up Jackie's bike.");
        break;
      case LPRArchAction.EnableTuned:
        this.SetFact(n"q003_jackie_motorcycle_upgraded", 1);
        vs.EnablePlayerVehicle(LPRTunedArchName(), true, false);
        this.SetFact(LPRMarkerFact(LPRReward.TunedArch), LPRMarkerGranted());
        this.QueueMessage("Lifepath reward: " + this.VehicleName(LPRTunedArchId()) + " added to your garage.");
        break;
      case LPRArchAction.ReplaceNormal:
        if VehicleComponent.IsMountedToVehicle(game, player) {
          // Never take a bike away from under V; try again later.
          this.Debug("tuned_arch: V is in a vehicle, replace later");
          this.ScheduleProcess(this.m_retryDelay);
          return;
        }
        this.SetFact(n"q003_jackie_motorcycle_upgraded", 1);
        vs.EnablePlayerVehicle(LPRTunedArchName(), true, false);
        vs.EnablePlayerVehicle(LPRNormalArchName(), false, true);
        this.SetFact(LPRMarkerFact(LPRReward.TunedArch), LPRMarkerGranted());
        this.QueueMessage("Lifepath reward: " + this.VehicleName(LPRNormalArchId()) + " replaced by "
          + this.VehicleName(LPRTunedArchId()) + ".");
        break;
      default:
    }
  }

  // The same check vanilla makes in The Pickup (Build_ScriptConditionType with
  // PlayerBuilds.Techie, CO_GreaterEq, MEDIUM, DeviceContentAssignment.q003).
  private func TechCheck(player: ref<PlayerPuppet>) -> Bool {
    let build: ref<PlayerBuild_Record> = TweakDBInterface.GetPlayerBuildRecord(t"PlayerBuilds.Techie");
    let content: ref<ContentAssignment_Record> =
      TweakDBInterface.GetContentAssignmentRecord(t"DeviceContentAssignment.q003");
    if !IsDefined(build) || !IsDefined(content) {
      LPRLog("tuned_arch: check records missing");
      return false;
    }
    let playerValue: Int32 = RPGManager.GetBuildScore(player, build);
    let checkValue: Int32 =
      RPGManager.GetBluelineBuildCheckValue(player, content, EGameplayChallengeLevel.MEDIUM);
    this.Debug("tuned_arch: Tech " + IntToString(playerValue) + " vs check " + IntToString(checkValue));
    return LPRCheckPasses(playerValue, checkValue);
  }

  private func GrantGalena() {
    let vs: ref<VehicleSystem> = GameInstance.GetVehicleSystem(this.GetGameInstance());
    if vs.IsVehiclePlayerUnlocked(LPRGalenaId()) {
      this.SetFact(LPRMarkerFact(LPRReward.Galena), LPRMarkerDeclined());
      return;
    }
    vs.EnablePlayerVehicle(LPRGalenaName(), true, false);
    this.SetFact(LPRMarkerFact(LPRReward.Galena), LPRMarkerGranted());
    this.QueueMessage("Lifepath reward: " + this.VehicleName(LPRGalenaId()) + " added to your garage.");
  }

  private func GrantJacket(player: ref<PlayerPuppet>) {
    let given: Int32 = this.GiveIfMissing(player, LPRJacketId());
    this.SetFact(LPRMarkerFact(LPRReward.Jacket), LPRMarkerAfter(given, 1));
    if given > 0 {
      this.QueueMessage("Lifepath reward: " + this.ItemName(LPRJacketId()) + " added to your inventory.");
    }
  }

  private func GrantOutfits(player: ref<PlayerPuppet>, lifepath: gamedataLifePath) {
    let items: array<TweakDBID> = LPROutfitItemsFor(lifepath);
    let given: Int32 = 0;
    for id in items {
      given += this.GiveIfMissing(player, id);
    }
    this.SetFact(LPRMarkerFact(LPRReward.Outfits), LPRMarkerAfter(given, ArraySize(items)));
    if given > 0 {
      this.QueueMessage("Lifepath reward: " + IntToString(given)
        + " outfit pieces of the other lifepaths added to your inventory.");
    }
  }

  private func GrantStickers() {
    let pms: ref<PhotoModeSystem> = GameInstance.GetPhotoModeSystem(this.GetGameInstance());
    let ids: array<TweakDBID> = LPRStickerIds();
    for id in ids {
      let ok: Bool = pms.UnlockPhotoModeItem(id);
      this.Debug("stickers: unlock " + TDBID.ToStringDEBUG(id) + " -> " + BoolToString(ok));
    }
    this.SetFact(LPRMarkerFact(LPRReward.Stickers), LPRMarkerGranted());
    this.QueueMessage("Lifepath reward: lifepath stickers unlocked in photo mode.");
  }

  private func GrantApparition(player: ref<PlayerPuppet>) {
    let owned: Bool = this.GetFact(n"kenshin_frank_owned") > 0
      || this.OwnsItem(player, LPRApparitionId())
      || this.OwnsItem(player, t"Items.Preset_Kenshin_Frank_Legendary");
    if owned {
      this.SetFact(LPRMarkerFact(LPRReward.Apparition), LPRMarkerDeclined());
      return;
    }
    GameInstance.GetTransactionSystem(this.GetGameInstance())
      .GiveItem(player, ItemID.FromTDBID(LPRApparitionId()), 1);
    // As looting it would: takes it out of the Dogtown black market stock.
    this.SetFact(n"kenshin_frank_owned", 1);
    this.SetFact(LPRMarkerFact(LPRReward.Apparition), LPRMarkerGranted());
    this.QueueMessage("Lifepath reward: " + this.ItemName(LPRApparitionId()) + " added to your inventory.");
  }

  // ---- helpers ----

  // V, if V is the controlled character right now (not Johnny, not loading).
  private func GetV() -> ref<PlayerPuppet> {
    let ps: ref<PlayerSystem> = GameInstance.GetPlayerSystem(this.GetGameInstance());
    if !IsDefined(ps) {
      return null;
    }
    let main: ref<PlayerPuppet> = ps.GetLocalPlayerMainGameObject() as PlayerPuppet;
    let controlled: ref<GameObject> = ps.GetLocalPlayerControlledGameObject();
    if !IsDefined(main) || !IsDefined(controlled) || main != controlled {
      return null;
    }
    if main.IsReplacer() {
      return null;
    }
    return main;
  }

  private func GetLifePath() -> gamedataLifePath {
    let ps: ref<PlayerSystem> = GameInstance.GetPlayerSystem(this.GetGameInstance());
    if !IsDefined(ps) {
      return gamedataLifePath.Invalid;
    }
    let main: ref<GameObject> = ps.GetLocalPlayerMainGameObject();
    if !IsDefined(main) {
      return gamedataLifePath.Invalid;
    }
    let pds: ref<PlayerDevelopmentSystem> = PlayerDevelopmentSystem.GetInstance(main);
    if !IsDefined(pds) {
      return gamedataLifePath.Invalid;
    }
    return pds.GetLifePath(main);
  }

  private func GetFact(name: CName) -> Int32 {
    return GameInstance.GetQuestsSystem(this.GetGameInstance()).GetFact(name);
  }

  private func SetFact(name: CName, value: Int32) {
    GameInstance.GetQuestsSystem(this.GetGameInstance()).SetFact(name, value);
    this.Debug("fact " + NameToString(name) + " = " + IntToString(value));
  }

  // Highest value of the reward's trigger facts.
  private func TriggerValue(r: LPRReward) -> Int32 {
    let facts: array<CName> = LPRTriggerFacts(r);
    let best: Int32 = 0;
    for fact in facts {
      let v: Int32 = this.GetFact(fact);
      if v > best {
        best = v;
      }
    }
    return best;
  }

  // Inventory only (equipped items included). The apartment stash cannot be
  // read from script outside the apartment.
  private func OwnsItem(player: ref<PlayerPuppet>, id: TweakDBID) -> Bool {
    let list: array<wref<gameItemData>>;
    if !GameInstance.GetTransactionSystem(this.GetGameInstance()).GetItemList(player, list) {
      return false;
    }
    for data in list {
      if IsDefined(data) && ItemID.GetTDBID(data.GetID()) == id {
        return true;
      }
    }
    return false;
  }

  private func GiveIfMissing(player: ref<PlayerPuppet>, id: TweakDBID) -> Int32 {
    if this.OwnsItem(player, id) {
      this.Debug("already owned: " + TDBID.ToStringDEBUG(id));
      return 0;
    }
    let ok: Bool = GameInstance.GetTransactionSystem(this.GetGameInstance())
      .GiveItem(player, ItemID.FromTDBID(id), 1);
    this.Debug("give " + TDBID.ToStringDEBUG(id) + " -> " + BoolToString(ok));
    return ok ? 1 : 0;
  }

  private func ItemName(id: TweakDBID) -> String {
    let rec: ref<Item_Record> = TweakDBInterface.GetItemRecord(id);
    if IsDefined(rec) {
      let name: String = LocKeyToString(rec.DisplayName());
      if StrLen(name) > 0 {
        return name;
      }
    }
    return TDBID.ToStringDEBUG(id);
  }

  private func VehicleName(id: TweakDBID) -> String {
    let rec: ref<Vehicle_Record> = TweakDBInterface.GetVehicleRecord(id);
    if IsDefined(rec) {
      let name: String = LocKeyToString(rec.DisplayName());
      if StrLen(name) > 0 {
        return name;
      }
    }
    return TDBID.ToStringDEBUG(id);
  }

  // ---- messages ----

  private func QueueMessage(text: String) {
    LPRLog(text);
    if !this.GetSettings().notifications {
      return;
    }
    ArrayPush(this.m_messages, text);
    this.ScheduleMessages(1.0);
  }

  private func ScheduleMessages(delay: Float) {
    if this.m_messagePending {
      return;
    }
    let cb: ref<LPRMessageCallback> = new LPRMessageCallback();
    cb.system = this;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, delay, false);
    this.m_messagePending = true;
  }

  // Shows one queued message per tick, but waits while a scene or Johnny
  // has control, so the message is not lost behind a cutscene.
  public func FlushMessages() {
    this.m_messagePending = false;
    if ArraySize(this.m_messages) == 0 {
      return;
    }
    let player: ref<PlayerPuppet> = this.GetV();
    let busy: Bool = !IsDefined(player) || PlayerPuppet.GetSceneTier(player) > 1;
    if busy && this.m_messageWaits < this.m_messageMaxWaits {
      this.m_messageWaits += 1;
      this.ScheduleMessages(this.m_messageDelay);
      return;
    }
    this.m_messageWaits = 0;
    let text: String = this.m_messages[0];
    ArrayErase(this.m_messages, 0);
    let msg: SimpleScreenMessage;
    msg.isShown = true;
    msg.isInstant = true;
    msg.duration = 4.0;
    msg.message = text;
    msg.type = SimpleMessageType.Undefined;
    GameInstance.GetBlackboardSystem(this.GetGameInstance())
      .Get(GetAllBlackboardDefs().UI_Notifications)
      .SetVariant(GetAllBlackboardDefs().UI_Notifications.OnscreenMessage, ToVariant(msg), true);
    if ArraySize(this.m_messages) > 0 {
      this.ScheduleMessages(this.m_messageDelay);
    }
  }
}
