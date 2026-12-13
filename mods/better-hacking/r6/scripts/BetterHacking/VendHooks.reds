// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Feature set 3 hooks (vending machines). Only @wrapMethod and @addMethod.
// The originals run unless an option of this mod is set away from vanilla:
// HackedEffect is then replaced by this mod's drop (the same vanilla drop
// paths, see VendSystem.reds). The PS hooks only set the hacks-left count of
// the machine's own PS before vanilla reads it; everything that touches other
// objects is handed to the vend system by entity ID and runs next frame.
// Names and signatures checked against the 2.51 scripts.

module BetterHacking

// ---- machine PS (VendingMachineControllerPS, also ice and weapon machines) ----

// Quickhack list of the machine: hacks-left count first (vanilla greys the
// distraction hack out at 0), then the Remote Breach for standalone machines.
@wrapMethod(VendingMachineControllerPS)
protected func GetQuickHackActions(out outActions: array<ref<DeviceAction>>, const context: script_ref<GetActionsContext>) {
  this.BHVendSync();
  wrappedMethod(outActions, context);
  this.BHVendAddBreach(outActions, context);
}

// A distraction quickhack started: vanilla counts the machine down; the
// system records the hack (restock time, witnesses, notification).
@wrapMethod(VendingMachineControllerPS)
public func OnQuickHackDistraction(evt: ref<QuickHackDistraction>) -> EntityNotificationType {
  this.BHVendSync();
  let result: EntityNotificationType = wrappedMethod(evt);
  if IsDefined(evt) && evt.IsStarted() {
    let system: ref<VendSystem> = VendSystem.Get(this.GetGameInstance());
    if IsDefined(system) {
      let executor: wref<GameObject> = evt.GetExecutor();
      system.NoteHack(this.GetMyEntityID(), this.BHVendType(), IsDefined(executor) && executor.IsPlayer());
    }
  }
  return result;
}

@addMethod(VendingMachineControllerPS)
public final func BHVendType() -> Int32 {
  if IsDefined(this as IceMachineControllerPS) {
    return BHVendTypeIce();
  }
  if IsDefined(this as WeaponVendingMachineControllerPS) {
    return BHVendTypeWeapons();
  }
  return BHVendTypeDrinks();
}

@addMethod(VendingMachineControllerPS)
public final func BHVendHackCount() -> Int32 {
  return this.m_hackCount;
}

// Sets the vanilla hacks-left count from the mod's record (only while an
// option needs records). A restocked machine is no longer sold out.
@addMethod(VendingMachineControllerPS)
public final func BHVendSync() {
  let system: ref<VendSystem> = VendSystem.Get(this.GetGameInstance());
  if !IsDefined(system) {
    return;
  }
  let id: EntityID = this.GetMyEntityID();
  let left: Int32 = system.RemainingFor(id, this.BHVendType(), this.m_hackCount);
  if left < 0 {
    return;
  }
  this.m_hackCount = left;
  if left <= 0 {
    this.m_isSoldOut = true;
  } else {
    if system.TakeRestocked(id) {
      this.m_isSoldOut = false;
      this.m_isReady = true;
    }
  }
}

@addMethod(VendingMachineControllerPS)
public final func BHVendSetSoldOut() {
  this.m_hackCount = 0;
  this.m_isSoldOut = true;
}

// The vanilla Remote Breach quickhack, with a copy of its record without the
// "connected to a backdoor" requirement (r6/tweaks, TweakXL). Machines on a
// network already get the vanilla one.
@addMethod(VendingMachineControllerPS)
public final func BHVendAddBreach(out actions: array<ref<DeviceAction>>, const context: script_ref<GetActionsContext>) {
  let system: ref<VendSystem> = VendSystem.Get(this.GetGameInstance());
  if !IsDefined(system) || !system.WantsStandaloneBreach(this.BHVendType()) {
    return;
  }
  if this.IsConnectedToBackdoorDevice() || this.HasQuickHacksDisabled() {
    return;
  }
  let action: ref<RemoteBreach> = new RemoteBreach();
  action.clearanceLevel = 2;
  action.SetUp(this);
  action.SetProperties();
  action.SetObjectActionID(t"DeviceAction.BHVendingRemoteBreach");
  action.SetExecutor(this.GetLocalPlayerControlledGameObject());
  action.SetAsQuickHack(this.WasActionPerformed(action.GetActionID(), EActionContext.QHack));
  // RAM, cooldown and other RPG checks of the record, as vanilla does for its own.
  let one: array<ref<DeviceAction>>;
  ArrayPush(one, action);
  this.EvaluateActionsRPGAvailabilty(one, context);
  if this.IsSoldOut() || this.m_hackCount < 1 {
    action.SetInactiveWithReason(false, "LocKey#7003");
  } else {
    if this.IsGlitching() || this.IsDistracting() {
      action.SetInactiveWithReason(false, "LocKey#7004");
    } else {
      if !this.IsON() {
        action.SetInactiveWithReason(false, "LocKey#7005");
      }
    }
  }
  ArrayPush(actions, action);
}

// ---- machine entity ----

@wrapMethod(VendingMachine)
protected func HackedEffect() {
  if !this.BHVendHacked() {
    wrappedMethod();
  }
}

// IceMachine has its own HackedEffect (ice from the machine's stock).
@wrapMethod(IceMachine)
protected func HackedEffect() {
  if !this.BHVendHacked() {
    wrappedMethod();
  }
}

// This mod's HackedEffect. Returns false to run the vanilla one (an option is
// off or everything is at vanilla values).
@addMethod(VendingMachine)
public final func BHVendHacked() -> Bool {
  let system: ref<VendSystem> = VendSystem.Get(this.GetGame());
  if !IsDefined(system) {
    return false;
  }
  let s: ref<Settings> = system.GetSettings();
  let ps: ref<VendingMachineControllerPS> = this.GetDevicePS();
  if !IsDefined(ps) || !system.IsTypeOn(s, ps.BHVendType()) {
    return false;
  }
  if BHVendIsVanillaDrop(s.vendDropMode, s.vendItemsPerHack, s.vendScaling) {
    return false;
  }
  // As vanilla: a machine shown as sold out gives nothing.
  if this.GetBlackboard().GetBool(GetAllBlackboardDefs().VendingMachineDeviceBlackboard.SoldOut) {
    return true;
  }
  let scale: Float = BHVendPlayerScale(GetPlayer(this.GetGame()), s);
  let count: Int32 = BHVendItemCount(ps.GetHackedItemCount(), s.vendItemsPerHack, scale);
  let dropped: Int32 = this.BHVendDrop(count, s);
  system.NoteDrops(this.GetEntityID(), dropped);
  if ps.IsSoldOut() {
    this.BHVendShowSoldOut(true);
  }
  return true;
}

// Drops `n` items by the drop rule, spread like vanilla (one every 0.2 s).
// Junk, money shards: given to the machine, then spawned (DelayHackedEvent).
// Stock: the vanilla free dispense from the machine's stock. Eddies: given to
// the machine, then spawned as one stack (BHVendStackDropEvent).
@addMethod(VendingMachine)
public final func BHVendDrop(n: Int32, s: ref<Settings>) -> Int32 {
  if !IsDefined(s) {
    return 0;
  }
  let isIce: Bool = IsDefined(this as IceMachine);
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGame());
  let junk: array<JunkItemRecord>;
  if IsDefined(this.m_vendorID) {
    junk = this.m_vendorID.GetJunkItemIDs();
  }
  let count: Int32 = BHVendClampItems(n);
  let dropped: Int32 = 0;
  let i: Int32 = 0;
  while i < count {
    let t: Float = Cast<Float>(i) / 5.0;
    let kind: Int32 = BHVendPickKind(s.vendDropMode, s.vendMixJunk, s.vendMixStock, s.vendMixShards,
      s.vendMixEddies, RandF());
    if kind == BHVendKindJunk() && !isIce && ArraySize(junk) > 0 {
      let jid: ItemID = ItemID.FromTDBID(junk[RandRange(0, ArraySize(junk))].m_junkItemID);
      if ItemID.IsValid(jid) && ts.GiveItem(this, jid, 1) {
        this.DelayHackedEvent(t, jid);
        dropped += 1;
      }
    } else {
      if kind == BHVendKindShard() {
        let sid: ItemID = ItemID.FromTDBID(BHVendShardRecord(s.vendShardTier));
        if ItemID.IsValid(sid) && ts.GiveItem(this, sid, 1) {
          this.DelayHackedEvent(t, sid);
          dropped += 1;
        }
      } else {
        if kind == BHVendKindEddies() {
          let amount: Int32 = BHVendEddies(s.vendEddies, RandF());
          let money: ItemID = MarketSystem.Money();
          if ts.GiveItem(this, money, amount) {
            let evt: ref<BHVendStackDropEvent> = new BHVendStackDropEvent();
            evt.itemID = money;
            evt.amount = amount;
            GameInstance.GetDelaySystem(this.GetGame()).DelayEvent(this, evt, t);
            dropped += 1;
          }
        } else {
          // Stock, and junk on ice machines or machines without a junk pool.
          this.DelayVendingMachineEvent(t, true, false);
          dropped += 1;
        }
      }
    }
    i += 1;
  }
  return dropped;
}

@addMethod(VendingMachine)
protected cb func OnBHVendStackDrop(evt: ref<BHVendStackDropEvent>) -> Bool {
  if !IsDefined(evt) || !ItemID.IsValid(evt.itemID) || evt.amount <= 0 {
    return false;
  }
  let drops: array<DropInstruction>;
  ArrayPush(drops, DropInstruction.Create(evt.itemID, evt.amount));
  GameInstance.GetLootManager(this.GetGame()).SpawnItemDropOfManyItems(this, drops, n"None", this.RandomizePosition());
  this.PlayItemFall();
  return true;
}

@addMethod(VendingMachine)
public final func BHVendShowSoldOut(soldOut: Bool) {
  this.SendSoldOutToUIBlackboard(soldOut);
  this.RefreshUI();
}

// ---- breach ----

// The vanilla dive of a device. For a vending machine without a network the
// Remote Breach ends here with nothing opened (no network name); the vend
// system opens the breach screen next frame.
@wrapMethod(Device)
protected func PerformDive(attempt: Int32, isRemote: Bool) {
  wrappedMethod(attempt, isRemote);
  if isRemote && IsDefined(this as VendingMachine) && !IsStringValid(this.GetDevicePS().GetNetworkName()) {
    let system: ref<VendSystem> = VendSystem.Get(this.GetGame());
    if IsDefined(system) {
      system.OfferBreach(this.GetEntityID());
    }
  }
}
