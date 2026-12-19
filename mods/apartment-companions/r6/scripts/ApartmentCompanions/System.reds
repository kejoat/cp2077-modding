// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// One scriptable system per game session. It reads the vanilla quest facts,
// keeps the mod's own state in quest facts (saved with the game, harmless
// after an uninstall) and runs a light poll every 2 s of real time: a few
// GetFact calls, the player's quest items and two distance checks. Near
// Nibbles, Petting.reds runs its own short prompt loop.
//
// Vanilla facts (verified in the 2.51 quest files, see DESIGN.md):
//   mws_wat_02_egg_placed, mws_wat_02_iguana_hatched  iguana quest mws_wat_02
//   q005_active, q005_done                            "The Heist"
//   q101_done                                         "Playing for Time"
//   nibbles_unlocked                                  Nibbles adopted (q003_stout)

module ApartmentCompanions

public class ApcoTickCallback extends DelayCallback {
  public let system: wref<ApcoSystem>;
  public let generation: Int32;

  public func Call() {
    if IsDefined(this.system) {
      this.system.OnTick(this.generation);
    }
  }
}

public class ApcoSystem extends ScriptableSystem {
  private let m_settings: ref<ApcoSettings>;
  private let m_player: wref<PlayerPuppet>;
  private let m_generation: Int32;
  private let m_placedListener: Uint32;
  private let m_writingRows: Bool;
  // Status rows (issue #20 lesson): never written from a menu or settings
  // callback; RefreshStatusRows only marks them, the gameplay tick writes.
  private let m_rowsDirty: Bool;
  private let m_rowsClearHatch: Bool;
  private let m_lastIguanaRow: String;
  private let m_lastCatRow: String;
  // 0.2.4 (issue #102): one debug line per wait for V to stand still.
  private let m_rowsWaitLogged: Bool;
  private let m_petting: ref<ApcoPetting>;
  private let m_cat: wref<NPCPuppet>;

  // Snapshot of the game state, refreshed by ReadState().
  private let m_now: Int32;
  private let m_placed: Bool;
  private let m_hatched: Bool;
  private let m_heistActive: Bool;
  private let m_heistDone: Bool;
  private let m_pftDone: Bool;
  private let m_hasEgg: Bool;
  private let m_catAdopted: Bool;
  private let m_hasCatFood: Bool;

  // Session state (not saved).
  private let m_inRoom: Bool;
  private let m_atCatSpot: Bool;
  private let m_eggContainer: wref<gameLootContainerBase>;
  private let m_highlightOn: Bool;
  private let m_eggSeenInWorld: Bool;
  private let m_queue: array<String>;
  // last room / cat-spot hint per kind and the game minute it was shown
  // (game thread only, from the visit tick; redscript 0.5.32 takes no
  // negative field initializer, hence the flags)
  private let m_iguanaHintShown: Bool;
  private let m_iguanaHintText: String;
  private let m_iguanaHintMinute: Int32;
  private let m_catHintShown: Bool;
  private let m_catHintText: String;
  private let m_catHintMinute: Int32;
  private let m_queueWait: Int32;

  public static func Get(game: GameInstance) -> ref<ApcoSystem> {
    return GameInstance
      .GetScriptableSystemsContainer(game)
      .Get(n"ApartmentCompanions.ApcoSystem") as ApcoSystem;
  }

  public func OnAttach() {
    this.m_settings = ApcoSettings.Create();
    ApcoRegisterChangeListener(this);
    this.m_petting = new ApcoPetting();
    this.m_petting.Init(this);
    ApcoDebug(this.m_settings, "loaded v0.2.8 (session start)");
  }

  public func OnDetach() {
    this.m_generation += 1;
    if IsDefined(this.m_petting) {
      this.m_petting.Shutdown();
    }
    this.m_petting = null;
    this.UnregisterFactListener();
    ApcoUnregisterChangeListener(this);
    if IsDefined(this.m_settings) {
      this.m_settings.Release();
    }
    this.m_settings = null;
  }

  public func GetSettings() -> ref<ApcoSettings> {
    return this.m_settings;
  }

  // Snapshot value, refreshed every tick (Petting.reds).
  public func IsCatAdopted() -> Bool {
    return this.m_catAdopted;
  }

  // From the NPCPuppet hook in Petting.reds, through the hand-over (also
  // before a player exists: only the reference is kept).
  public func OnCatAttached(cat: ref<NPCPuppet>) {
    this.m_cat = cat;
    ApcoDebug(this.m_settings, "petting: Nibbles attached (" + ApcoPetting.Describe(cat) + ", adopted " + BoolToString(this.m_catAdopted) + ")");
  }

  public func GetCat() -> ref<NPCPuppet> {
    return this.m_cat;
  }

  public func GetPetting() -> ref<ApcoPetting> {
    return this.m_petting;
  }

  public func DebugOn() -> Bool {
    return IsDefined(this.m_settings) && this.m_settings.debugLog;
  }

  // Mod Settings callback (by name), after the user applied changes. The next
  // tick picks the new values up; here only the debug line.
  public cb func OnModSettingsChange() -> Void {
    if !this.m_writingRows {
      ApcoDebug(this.m_settings, "settings changed");
    }
  }

  // Player in the world: after loading a save and after the new-game spawn.
  public func OnPlayerReady(player: ref<PlayerPuppet>) {
    if !IsDefined(player) {
      return;
    }
    // 0.2.4 (issue #102): the main-menu puppet ran this whole path at every
    // game start and wrote its own status texts, so the first real load
    // rewrote them (AcceptChanges) right after V gained control.
    if !ApcoLogic.IsGameplayPlayer(player.GetRecordID() == t"Character.Player_Puppet_Menu", player.IsReplacer()) {
      ApcoDebug(this.m_settings, "player ready ignored (main menu puppet or replacer)");
      return;
    }
    this.m_player = player;
    this.m_inRoom = false;
    this.m_atCatSpot = false;
    ArrayClear(this.m_queue);
    this.m_queueWait = 0;
    this.RegisterFactListener();
    this.ReadState();
    this.TrackEgg();
    this.RefreshStatusRows(false);
    if IsDefined(this.m_petting) {
      this.m_petting.OnPlayerReady(player);
    }
    this.m_generation += 1;
    this.ScheduleTick();
    ApcoDebug(this.m_settings, "player ready, game minute " + IntToString(this.m_now));
  }

  private func ScheduleTick() {
    let cb: ref<ApcoTickCallback> = new ApcoTickCallback();
    cb.system = this;
    cb.generation = this.m_generation;
    GameInstance.GetDelaySystem(this.GetGameInstance()).DelayCallback(cb, 2.0, false);
  }

  public func OnTick(generation: Int32) {
    if generation != this.m_generation || !IsDefined(this.m_player) || !IsDefined(this.m_settings) {
      return;
    }
    this.ReadState();
    this.TrackEgg();
    this.UpdateIguana();
    this.UpdateHeist();
    this.UpdateVisits();
    this.PumpMessages();
    if IsDefined(this.m_petting) {
      this.m_petting.OnSlowTick();
    }
    this.FlushStatusRows();
    this.ScheduleTick();
  }

  // ------------------------------------------------------------------ state

  private func Quests() -> ref<QuestsSystem> {
    return GameInstance.GetQuestsSystem(this.GetGameInstance());
  }

  private func NowMinutes() -> Int32 {
    let t: GameTime = GameInstance.GetTimeSystem(this.GetGameInstance()).GetGameTime();
    return GameTime.GetSeconds(t) / 60;
  }

  private func ReadState() {
    let qs: ref<QuestsSystem> = this.Quests();
    this.m_now = this.NowMinutes();
    this.m_placed = qs.GetFact(n"mws_wat_02_egg_placed") > 0;
    this.m_hatched = qs.GetFact(n"mws_wat_02_iguana_hatched") > 0;
    this.m_heistActive = qs.GetFact(n"q005_active") > 0;
    this.m_heistDone = qs.GetFact(n"q005_done") > 0;
    this.m_pftDone = qs.GetFact(n"q101_done") > 0;
    this.m_catAdopted = qs.GetFact(n"nibbles_unlocked") > 0;
    let player: ref<PlayerPuppet> = this.m_player;
    this.m_hasEgg = IsDefined(player) && ApcoHasQuestItem(player, t"Items.q005_iguana_egg");
    this.m_hasCatFood = IsDefined(player)
      && GameInstance
        .GetTransactionSystem(this.GetGameInstance())
        .GetItemQuantity(player, ItemID.CreateQuery(t"Items.LowQualityFood11")) > 0;
  }

  // Starts the mod's own clock once the egg is in the bowl. "Exact" when the
  // mod saw the bowl empty before (placement observed); otherwise the egg was
  // placed before the install and the clock starts now (a lower bound).
  private func TrackEgg() {
    let qs: ref<QuestsSystem> = this.Quests();
    if !this.m_placed {
      if qs.GetFact(n"apco_seen_unplaced") == 0 {
        qs.SetFact(n"apco_seen_unplaced", 1);
      }
      return;
    }
    if this.m_hatched || qs.GetFact(n"apco_egg_start") > 0 {
      return;
    }
    let exact: Int32 = qs.GetFact(n"apco_seen_unplaced") > 0 ? 1 : 0;
    qs.SetFact(n"apco_egg_start", ApcoLogic.EncodeStart(this.m_now));
    qs.SetFact(n"apco_egg_exact", exact);
    ApcoDebug(this.m_settings, "egg tracked from game minute " + IntToString(this.m_now) + ", exact " + IntToString(exact));
  }

  private func RegisterFactListener() {
    if this.m_placedListener == 0u {
      this.m_placedListener = this.Quests().RegisterListener(n"mws_wat_02_egg_placed", this, n"OnEggPlacedFact");
    }
  }

  private func UnregisterFactListener() {
    if this.m_placedListener != 0u {
      this.Quests().UnregisterListener(n"mws_wat_02_egg_placed", this.m_placedListener);
    }
    this.m_placedListener = 0u;
  }

  // Fact listener: records the placement time without waiting for the poll.
  // Quest facts can change on any thread: only the value is checked here, the
  // state is read and written in the hand-over callback (0.2.2).
  public func OnEggPlacedFact(value: Int32) {
    if value > 0 {
      let none: EntityID;
      ApcoHand(this.GetGameInstance(), ApcoHandOp.EggPlaced, none);
    }
  }

  public func OnEggPlaced() {
    if IsDefined(this.m_player) {
      this.ReadState();
      this.TrackEgg();
    }
  }

  private func IguanaStage() -> ApcoIguanaStage {
    return ApcoLogic
      .IguanaStage(
        this.m_settings.iguanaEnabled,
        this.m_placed,
        this.m_hatched,
        this.m_heistDone,
        this.m_pftDone,
        this.m_hasEgg
      );
  }

  private func CatStage() -> ApcoCatStage {
    return ApcoLogic.CatStage(this.m_settings.catHints, this.m_catAdopted, this.m_pftDone);
  }

  public func IguanaStatusText() -> String {
    let qs: ref<QuestsSystem> = this.Quests();
    let elapsed: Int32 = ApcoLogic.ElapsedMinutes(qs.GetFact(n"apco_egg_start"), this.m_now);
    let remaining: Int32 = ApcoLogic
      .RemainingMinutes(elapsed, ApcoLogic.DurationMinutes(this.m_settings.hatchDays));
    return ApcoTexts
      .IguanaStatus(
        this.IguanaStage(),
        elapsed,
        remaining,
        qs.GetFact(n"apco_egg_exact") > 0,
        qs.GetFact(n"apco_hatched_by_mod") > 0
      );
  }

  public func CatStatusText() -> String {
    return ApcoTexts.CatStatus(this.CatStage(), this.m_hasCatFood);
  }

  // ------------------------------------------------------------------ iguana

  private func UpdateIguana() {
    let s: ref<ApcoSettings> = this.m_settings;
    let qs: ref<QuestsSystem> = this.Quests();
    if s.hatchNow {
      // One-shot: act once, then switch the setting off again.
      if ApcoLogic.ShouldHatch(s.iguanaEnabled, this.m_placed, this.m_hatched, 0, this.m_now, s.hatchDays, true) {
        this.Hatch("Hatch now");
      } else if s.iguanaEnabled && !this.m_hatched {
        this.Queue(ApcoTexts.NothingToHatch());
      }
      s.hatchNow = false;
      this.RefreshStatusRows(true);
      return;
    }
    if ApcoLogic
      .ShouldHatch(
        s.iguanaEnabled,
        this.m_placed,
        this.m_hatched,
        qs.GetFact(n"apco_egg_start"),
        this.m_now,
        s.hatchDays,
        false
      ) {
      this.Hatch("duration " + IntToString(s.hatchDays) + " d reached");
      return;
    }
    let stage: ApcoIguanaStage = this.IguanaStage();
    if ApcoLogic.ShouldRestoreEgg(s.restoreEgg, qs.GetFact(n"apco_egg_restored") > 0, stage) {
      qs.SetFact(n"apco_egg_restored", 1);
      let player: ref<PlayerPuppet> = this.m_player;
      GameInstance
        .GetTransactionSystem(this.GetGameInstance())
        .GiveItem(player, ItemID.CreateQuery(t"Items.q005_iguana_egg"), 1);
      this.Queue(ApcoTexts.EggRestored());
      ApcoLog("missed iguana egg restored");
    }
  }

  // Setting the vanilla fact ends the quest's wait: its scene node reacts to
  // the fact and spawns the iguana. The quest's own 90-day timer later sets
  // the same fact again, which changes nothing.
  private func Hatch(reason: String) {
    let qs: ref<QuestsSystem> = this.Quests();
    qs.SetFact(n"mws_wat_02_iguana_hatched", 1);
    qs.SetFact(n"apco_hatched_by_mod", 1);
    this.m_hatched = true;
    if this.m_settings.iguanaHints {
      // The hatch message counts as the once-per-playthrough final hint.
      qs.SetFact(n"apco_hatched_hint_done", 1);
      this.Queue(ApcoTexts.Hatched());
    }
    ApcoLog("iguana hatched: " + reason);
  }

  // ------------------------------------------------------------------ heist

  // From the loot container hooks (Heist.reds), through the hand-over.
  public func OnLootContainerReady(container: ref<gameLootContainerBase>) {
    if !IsDefined(container) || !IsDefined(this.m_settings) || !this.m_settings.iguanaEnabled {
      return;
    }
    if this.Quests().GetFact(n"q005_active") <= 0 {
      return;
    }
    if !ApcoContainerHasItem(container, t"Items.q005_iguana_egg") {
      return;
    }
    if !IsDefined(this.m_eggContainer) {
      ApcoDebug(this.m_settings, "iguana egg container found");
    }
    this.m_eggContainer = container;
    this.m_highlightOn = false;
  }

  private func UpdateHeist() {
    let s: ref<ApcoSettings> = this.m_settings;
    let qs: ref<QuestsSystem> = this.Quests();
    let applies: Bool = ApcoLogic
      .HeistHintApplies(s.iguanaEnabled, this.m_heistActive, this.m_hasEgg, this.m_placed, this.m_hatched);
    let container: ref<gameLootContainerBase> = this.m_eggContainer;
    if !IsDefined(container) {
      this.m_highlightOn = false;
    }
    if applies && IsDefined(container) {
      this.m_eggSeenInWorld = true;
      if NotEquals(s.heistHighlight, this.m_highlightOn) {
        container.ApcoSetQuestHighlight(s.heistHighlight);
        this.m_highlightOn = s.heistHighlight;
        ApcoDebug(this.m_settings, "egg highlight " + BoolToString(s.heistHighlight));
      }
      if s.heistMessage && qs.GetFact(n"apco_heist_hint_done") == 0 {
        let player: ref<PlayerPuppet> = this.m_player;
        let d: Float = Vector4.Distance(player.GetWorldPosition(), container.GetWorldPosition());
        if d < 12.0 {
          qs.SetFact(n"apco_heist_hint_done", 1);
          this.Queue(ApcoTexts.HeistNearEgg());
        }
      }
    } else if !applies && this.m_highlightOn && IsDefined(container) && !this.m_hasEgg {
      // Feature switched off while the egg is still there: undo the mark.
      container.ApcoSetQuestHighlight(false);
      this.m_highlightOn = false;
    }
    if this.m_heistActive && this.m_hasEgg && this.m_eggSeenInWorld {
      this.m_eggSeenInWorld = false;
      this.m_highlightOn = false;
      if s.iguanaEnabled && s.heistMessage && qs.GetFact(n"apco_egg_taken_hint_done") == 0 {
        qs.SetFact(n"apco_egg_taken_hint_done", 1);
        this.Queue(ApcoTexts.EggTaken());
      }
    }
  }

  // ------------------------------------------------------------------ visits

  // Anchors in V's Megabuilding H10 apartment, from the quest sectors (see
  // DESIGN.md): the centre of trigger #mws_wat_02_tr_interior_v_room (the
  // room with the egg bowl, radius about 5.8 m) and the cat spot outside the
  // door (#q003_tr_cat_spot / #q003_ws_cat_spot_eat).
  private func UpdateVisits() {
    let player: ref<PlayerPuppet> = this.m_player;
    let pos: Vector4 = player.GetWorldPosition();
    let room: Vector4 = Vector4(-1383.3, 1270.9, 123.1, 1.0);
    let catSpot: Vector4 = Vector4(-1397.0, 1252.8, 123.0, 1.0);

    let inRoom: Bool = ApcoLogic
      .NextInside(this.m_inRoom, Vector4.Distance2D(pos, room), pos.Z - room.Z, 6.0, 8.5, 2.5);
    if inRoom && !this.m_inRoom {
      ApcoDebug(this.m_settings, "entered V's room");
      if this.m_settings.iguanaHints {
        let stage: ApcoIguanaStage = this.IguanaStage();
        let text: String = this.IguanaStatusText();
        let now: Int32 = this.NowMinutes();
        let last: Int32 = this.m_iguanaHintShown ? this.m_iguanaHintMinute : -1;
        let finalShown: Bool = this.Quests().GetFact(n"apco_hatched_hint_done") > 0;
        if ApcoLogic.IguanaRoomHintDue(stage, finalShown, this.m_iguanaHintText, text, last, now, this.m_settings.iguanaHintRepeatHours) {
          this.m_iguanaHintShown = true;
          this.m_iguanaHintText = text;
          this.m_iguanaHintMinute = now;
          if Equals(stage, ApcoIguanaStage.Hatched) {
            this.Quests().SetFact(n"apco_hatched_hint_done", 1);
          }
          this.Queue(text);
        }
      }
      this.QueueCatHint();
    }
    this.m_inRoom = inRoom;

    let atCat: Bool = ApcoLogic
      .NextInside(this.m_atCatSpot, Vector4.Distance2D(pos, catSpot), pos.Z - catSpot.Z, 3.5, 6.0, 2.5);
    if atCat && !this.m_atCatSpot {
      ApcoDebug(this.m_settings, "at the cat spot");
      this.QueueCatHint();
    }
    this.m_atCatSpot = atCat;
  }

  private func QueueCatHint() {
    let stage: ApcoCatStage = this.CatStage();
    if Equals(stage, ApcoCatStage.BeforePlayingForTime) || Equals(stage, ApcoCatStage.Ready) {
      let text: String = this.CatStatusText();
      let now: Int32 = this.NowMinutes();
      let last: Int32 = this.m_catHintShown ? this.m_catHintMinute : -1;
      if ApcoLogic.HintDue(this.m_catHintText, text, last, now, this.m_settings.catHintRepeatHours) {
        this.m_catHintShown = true;
        this.m_catHintText = text;
        this.m_catHintMinute = now;
        this.Queue(text);
      }
    }
  }

  // ------------------------------------------------------------------ output

  // Messages share one on-screen slot, so they are shown one after another.
  private func Queue(text: String) {
    if !ArrayContains(this.m_queue, text) {
      ArrayPush(this.m_queue, text);
    }
  }

  private func PumpMessages() {
    if this.m_queueWait > 0 {
      this.m_queueWait -= 1;
      return;
    }
    if ArraySize(this.m_queue) == 0 {
      return;
    }
    let text: String = this.m_queue[0];
    ArrayErase(this.m_queue, 0);
    ApcoShowMessage(this.GetGameInstance(), text, 7.0);
    ApcoDebug(this.m_settings, "message: " + text);
    this.m_queueWait = 3;
  }

  // Marks the status rows for the next gameplay tick (player ready, Hatch
  // now). Writing them (ModSettings.AcceptChanges rewrites user.ini, re-runs
  // the key binding pass and calls every mod's OnModSettingsChange) never
  // happens inside a menu or settings callback (issue #20).
  public func RefreshStatusRows(clearHatchNow: Bool) {
    this.m_rowsDirty = true;
    if clearHatchNow {
      this.m_rowsClearHatch = true;
    }
  }

  // Runs at the end of each tick (every 2 s in the world): writes the rows
  // when they were marked or their text changed, so they are current before
  // the player opens the pause menu. Compare before write: no write when
  // nothing changed.
  private func FlushStatusRows() {
    if !IsDefined(this.m_settings) || !IsDefined(this.m_player) || this.m_writingRows {
      return;
    }
    let iguana: String = this.IguanaStatusText();
    let cat: String = this.CatStatusText();
    if !this.m_rowsDirty && Equals(iguana, this.m_lastIguanaRow) && Equals(cat, this.m_lastCatRow) {
      return;
    }
    // 0.2.4 (issue #102): AcceptChanges re-runs the game's key-binding pass;
    // never while V moves (it cut the sprint). Retried on the next tick.
    if !this.PlayerStill() {
      if !this.m_rowsWaitLogged {
        this.m_rowsWaitLogged = true;
        ApcoDebug(this.m_settings, "status rows waiting until V stands still");
      }
      return;
    }
    this.m_rowsWaitLogged = false;
    this.m_writingRows = true;
    let ok: Bool = ApcoWriteSettingRows(iguana, cat, this.m_rowsClearHatch);
    this.m_writingRows = false;
    if ok {
      this.m_rowsDirty = false;
      this.m_rowsClearHatch = false;
      this.m_lastIguanaRow = iguana;
      this.m_lastCatRow = cat;
    } else {
      ApcoDebug(this.m_settings, "status rows not written (Mod Settings missing or unsaved changes), retry next tick");
    }
  }

  // 0.2.4 (issue #102): V stands still on foot, outside combat (player state
  // machine blackboard). Without the blackboard: not still (try again later).
  private func PlayerStill() -> Bool {
    let player: ref<PlayerPuppet> = this.m_player;
    if !IsDefined(player) {
      return false;
    }
    let psm: ref<IBlackboard> = player.GetPlayerStateMachineBlackboard();
    if !IsDefined(psm) {
      return false;
    }
    let d: ref<PlayerStateMachineDef> = GetAllBlackboardDefs().PlayerStateMachine;
    return ApcoLogic.RowWriteAllowed(psm.GetInt(d.Locomotion), psm.GetBool(d.IsMovingHorizontally),
      psm.GetBool(d.MountedToVehicle), player.IsInCombat());
  }
}

// Quest items only: a short list, compared by record, independent of seeds.
public func ApcoHasQuestItem(owner: ref<GameObject>, record: TweakDBID) -> Bool {
  let items: array<wref<gameItemData>>;
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(owner.GetGame());
  if !ts.GetItemListByTag(owner, n"Quest", items) {
    return false;
  }
  for item in items {
    if IsDefined(item) && ItemID.GetTDBID(item.GetID()) == record {
      return true;
    }
  }
  return false;
}

public func ApcoContainerHasItem(owner: ref<GameObject>, record: TweakDBID) -> Bool {
  let items: array<wref<gameItemData>>;
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(owner.GetGame());
  if !ts.GetItemList(owner, items) {
    return false;
  }
  for item in items {
    if IsDefined(item) && ItemID.GetTDBID(item.GetID()) == record {
      return true;
    }
  }
  return false;
}

// Player in the world: after loading a save and after the new-game spawn.
@wrapMethod(PlayerPuppet)
protected cb func OnMakePlayerVisibleAfterSpawn(evt: ref<EndGracePeriodAfterSpawn>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  let sys: ref<ApcoSystem> = ApcoSystem.Get(this.GetGame());
  if IsDefined(sys) {
    ApcoHand(this.GetGame(), ApcoHandOp.PlayerReady, this.GetEntityID());
  }
  return result;
}

// (0.2.0) No pause-menu hook any more: the status rows are kept current by
// the gameplay tick (FlushStatusRows), never written from a menu callback.
