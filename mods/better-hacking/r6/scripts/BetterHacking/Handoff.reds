// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Thread safety (0.3.2, issue #19). The game runs many script callbacks on its
// worker threads, several at the same time: entity events (OnRevealDeviceRequest,
// status effects, deaths), effectors, and script tasks such as the role-mappin
// task of every device that streams in (DelaySystem.QueueTask, stage Any), which
// asks the device for its quickhacks. Two hooks that push into the same script
// array at once corrupt the game's heap, and the game crashes later somewhere
// else. Crash dumps of 2026-12-13 showed exactly that: ArrayPush in
// TagSystem.Offer from OnRevealDeviceRequest on a worker thread, and a heap
// block handed out twice right after VendSystem records were written from the
// role-mappin task of a vending machine.
//
// So a hook never writes a list or a reference field of a system. It reads a few
// plain settings, and hands its IDs to a DelaySystem callback of its own (a new
// object per event, nothing shared). The callbacks run in the delay system's
// update, one after the other, next frame, together with the systems' pumps;
// all shared state is written there.

module BetterHacking

enum BHHandOp {
  TagOffer = 0,
  AutoTagEnded = 1,
  TraceDown = 2,
  VendSync = 3,
  VendHack = 4,
  VendJackpot = 5,
  VendBreach = 6,
  TraceRegen = 7,
  TraceNote = 8,
  TraceBump = 9,
}

public class BHHandoffCallback extends DelayCallback {
  public let game: GameInstance;
  public let op: BHHandOp;
  public let kind: BHIntakeKind;
  public let id: EntityID;
  public let altId: EntityID;
  public let flag: Bool;
  public let type: Int32;
  public let count: Int32;
  public let value: Float;

  public func Call() {
    BHRunHandoff(this);
  }
}

// Hook side: one new callback per event, handed to the (native) delay system.
public func BHHandoff(game: GameInstance, op: BHHandOp, id: EntityID) -> ref<BHHandoffCallback> {
  let hand: ref<BHHandoffCallback> = new BHHandoffCallback();
  hand.game = game;
  hand.op = op;
  hand.id = id;
  return hand;
}

public func BHPost(hand: ref<BHHandoffCallback>) {
  if IsDefined(hand) && EntityID.IsDefined(hand.id) {
    let st: ref<BHScanStats> = BHHookScanStats(hand.game);
    if IsDefined(st) {
      st.posted += 1;
    }
    GameInstance.GetDelaySystem(hand.game).DelayCallbackNextFrame(hand);
  }
}

public func BHHandTag(game: GameInstance, kind: BHIntakeKind, id: EntityID, altId: EntityID) {
  let hand: ref<BHHandoffCallback> = BHHandoff(game, BHHandOp.TagOffer, id);
  hand.kind = kind;
  hand.altId = altId;
  BHPost(hand);
}

public func BHHandAutoTagEnded(game: GameInstance, id: EntityID, wasTaggedBefore: Bool) {
  let hand: ref<BHHandoffCallback> = BHHandoff(game, BHHandOp.AutoTagEnded, id);
  hand.flag = wasTaggedBefore;
  BHPost(hand);
}

public func BHHandTraceDown(game: GameInstance, id: EntityID) {
  BHPost(BHHandoff(game, BHHandOp.TraceDown, id));
}

// Vending machines: `type` is the machine type, `count` the vanilla hacks-left
// value of its PS at the time of the hook, `flag` "hacked by the player".
public func BHHandVend(game: GameInstance, op: BHHandOp, id: EntityID, type: Int32, count: Int32, flag: Bool) {
  let hand: ref<BHHandoffCallback> = BHHandoff(game, op, id);
  hand.type = type;
  hand.count = count;
  hand.flag = flag;
  BHPost(hand);
}

// Trace hooks (0.3.3): `type` is the trace source or the hack category, `flag`
// the action's scaleUploadTime, `value` the activation time or the awareness
// cost, `count` the trace token the hook saw.
public func BHHandTrace(game: GameInstance, op: BHHandOp, id: EntityID, altId: EntityID, type: Int32, flag: Bool,
    value: Float, count: Int32) {
  let hand: ref<BHHandoffCallback> = BHHandoff(game, op, id);
  hand.altId = altId;
  hand.type = type;
  hand.flag = flag;
  hand.value = value;
  hand.count = count;
  BHPost(hand);
}

// Callback side (delay system update): the systems are looked up again here.
public func BHRunHandoff(hand: ref<BHHandoffCallback>) {
  if !IsDefined(hand) {
    return;
  }
  let counter: ref<TagSystem> = TagSystem.Get(hand.game);
  if IsDefined(counter) {
    counter.NoteHandoffRun();
  }
  switch hand.op {
    case BHHandOp.TagOffer:
      let tags: ref<TagSystem> = TagSystem.Get(hand.game);
      if IsDefined(tags) {
        tags.Offer(hand.kind, hand.id, hand.altId);
      }
      break;
    case BHHandOp.AutoTagEnded:
      let retag: ref<TagSystem> = TagSystem.Get(hand.game);
      if IsDefined(retag) {
        retag.OnAutoTagEnded(hand.id, hand.flag);
      }
      break;
    case BHHandOp.TraceDown:
      let trace: ref<TraceSystem> = TraceSystem.Get(hand.game);
      if IsDefined(trace) {
        trace.OfferDown(hand.id);
      }
      break;
    case BHHandOp.TraceRegen:
      let regen: ref<TraceSystem> = TraceSystem.Get(hand.game);
      if IsDefined(regen) {
        regen.OnRegenSet(hand.id, hand.altId, IntEnum<BHTraceSource>(hand.type), hand.flag, hand.value);
      }
      break;
    case BHHandOp.TraceNote:
      let note: ref<TraceSystem> = TraceSystem.Get(hand.game);
      if IsDefined(note) {
        note.NoteCategory(hand.type);
      }
      break;
    case BHHandOp.TraceBump:
      let bump: ref<TraceSystem> = TraceSystem.Get(hand.game);
      if IsDefined(bump) {
        bump.ApplyBump(hand.count, hand.value, hand.type);
      }
      break;
    default:
      let vend: ref<VendSystem> = VendSystem.Get(hand.game);
      if IsDefined(vend) {
        vend.RunHandoff(hand.op, hand.id, hand.type, hand.count, hand.flag);
      }
      break;
  }
}
