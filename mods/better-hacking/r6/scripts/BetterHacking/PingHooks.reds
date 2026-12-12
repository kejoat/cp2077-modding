// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Where Ping (and optics) reveals are picked up. Only @wrapMethod (always
// calling the original) and @addField. Nothing is tagged inside these events:
// they only feed the tag system's queue. Names checked against the 2.51 bundle.

module BetterHacking

// Mirror of the vanilla AutoTag stack (ScriptedPuppet.m_currentTagsStack is
// private), plus whether the NPC was tagged before the first AutoTag effect.
@addField(NPCPuppet)
public let bhAutoTagStack: Int32;

@addField(NPCPuppet)
public let bhTaggedBeforeAutoTag: Bool;

// NPC Ping: the target gets a Ping effect (tags Ping), its squadmates a
// PingMark effect (tags Ping + PingMark), both with the player as instigator.
// Netrunners get no "PingQuickhack" reveal, but the same status effects, so
// they are caught here as well. The Intelligence perk aura (Int60_Ping) is not
// the quickhack and is ignored.
@wrapMethod(NPCPuppet)
protected cb func OnStatusEffectApplied(evt: ref<ApplyStatusEffectEvent>) -> Bool {
  let tags: array<CName>;
  let isPing: Bool = false;
  if IsDefined(evt.staticData) {
    tags = evt.staticData.GameplayTags();
    isPing = ArrayContains(tags, n"Ping");
    if ArrayContains(tags, n"AutoTag") {
      if this.bhAutoTagStack <= 0 {
        this.bhAutoTagStack = 0;
        this.bhTaggedBeforeAutoTag = this.IsTaggedinFocusMode();
      }
      this.bhAutoTagStack += 1;
    }
  }
  if isPing {
    BHTrace(this.GetGame(), "NPCPuppet.OnStatusEffectApplied Ping, before wrapped", this);
  }
  let result: Bool = wrappedMethod(evt);
  if isPing && evt.isNewApplication && !ArrayContains(tags, n"Int60_Ping") {
    BHOnNpcPingEffect(this, evt.instigatorEntityID, ArrayContains(tags, n"PingMark"));
  }
  return result;
}

@wrapMethod(NPCPuppet)
protected cb func OnStatusEffectRemoved(evt: ref<RemoveStatusEffect>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(evt.staticData) {
    let tags: array<CName> = evt.staticData.GameplayTags();
    if ArrayContains(tags, n"AutoTag") && this.bhAutoTagStack > 0 {
      this.bhAutoTagStack -= 1;
      if this.bhAutoTagStack == 0 {
        let wasTagged: Bool = this.bhTaggedBeforeAutoTag;
        this.bhTaggedBeforeAutoTag = false;
        let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
        if IsDefined(system) {
          system.OnAutoTagEnded(this, wasTagged);
        }
      }
    }
  }
  return result;
}

public func BHOnNpcPingEffect(npc: ref<NPCPuppet>, instigator: EntityID, isMark: Bool) {
  let game: GameInstance = npc.GetGame();
  let player: ref<PlayerPuppet> = GetPlayer(game);
  if !IsDefined(player) || !(instigator == player.GetEntityID()) {
    return;
  }
  let system: ref<TagSystem> = TagSystem.Get(game);
  if !IsDefined(system) {
    return;
  }
  if isMark {
    system.OfferPingMark(npc);
  } else {
    system.OnPingSource(npc, false);
  }
}

// Device Ping by the player. The action can be forwarded to the access point
// of the network, so the pinged device is taken from the action's own
// persistent ID, not from `this`. NPC Pings also send PingDevice actions to
// the access points, but without an executor; those are ignored here.
@wrapMethod(Device)
protected cb func OnActionPing(evt: ref<PingDevice>) -> Bool {
  let executor: wref<GameObject> = evt.GetExecutor();
  let byPlayer: Bool = IsDefined(executor) && executor.IsPlayer();
  if byPlayer {
    BHTrace(this.GetGame(), "Device.OnActionPing by player, before wrapped", this);
  }
  let result: Bool = wrappedMethod(evt);
  if byPlayer {
    BHTrace(this.GetGame(), "Device.OnActionPing wrapped done", this);
    let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
    if IsDefined(system) {
      let pinged: ref<GameObject> = GameInstance.FindEntityByID(this.GetGame(),
        PersistentID.ExtractEntityID(evt.GetPersistentID())) as GameObject;
      if !IsDefined(pinged) {
        pinged = this;
      }
      system.OnPingSource(pinged, true);
    }
  }
  return result;
}

// Network reveal from a Ping link. Scanning sends the same reveal, so the tag
// system accepts it only inside the Ping window.
@wrapMethod(Device)
protected cb func OnRevealDeviceRequest(evt: ref<RevealDeviceRequest>) -> Bool {
  if evt.shouldReveal && evt.linkData.isPing {
    BHTrace(this.GetGame(), "Device.OnRevealDeviceRequest Ping link, before wrapped", this);
  }
  let result: Bool = wrappedMethod(evt);
  if evt.shouldReveal && evt.linkData.isPing && Equals(evt.linkData.linkType, ELinkType.NETWORK) {
    let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
    if IsDefined(system) {
      system.OfferNetworkDevice(this);
    }
  }
  return result;
}

// Optics: Kiroshi highlight effectors reveal enemies continuously.
@wrapMethod(HighlightEffector)
protected final func RevealObject(owner: wref<GameObject>, object: wref<GameObject>, reveal: Bool, lifetime: Float) {
  wrappedMethod(owner, object, reveal, lifetime);
  if reveal && IsDefined(object as NPCPuppet) && IsDefined(owner) && owner.IsPlayer()
      && IsDefined(this as KiroshiHighlightEffector) {
    let system: ref<TagSystem> = TagSystem.Get(owner.GetGame());
    if IsDefined(system) {
      system.OfferOptics(object);
    }
  }
}

// Optics: the "automatic tagging" stat reveals an enemy that notices V.
@wrapMethod(PlayerPuppet)
public final static func SendOnBeingNoticed(player: wref<PlayerPuppet>, objectThatNoticed: wref<GameObject>) {
  wrappedMethod(player, objectThatNoticed);
  if !IsDefined(player) || !IsDefined(objectThatNoticed as NPCPuppet) {
    return;
  }
  let value: Float = GameInstance.GetStatsSystem(player.GetGame())
    .GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.HasAutomaticTagging);
  if value > 0.0 {
    let system: ref<TagSystem> = TagSystem.Get(player.GetGame());
    if IsDefined(system) {
      system.OfferOptics(objectThatNoticed);
    }
  }
}

// Debug line for the entry of a Ping hook (target class and entity id), written
// before the vanilla method runs so a crash inside it leaves this as the last
// line of the log. Costs nothing with the debug log off.
public func BHTrace(game: GameInstance, hook: String, obj: wref<GameObject>) {
  let system: ref<TagSystem> = TagSystem.Get(game);
  if IsDefined(system) {
    BHDebug(system.GetSettings(), hook + ": " + BHObjectName(obj));
  }
}
