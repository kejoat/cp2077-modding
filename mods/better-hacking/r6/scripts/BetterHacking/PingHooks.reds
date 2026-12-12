// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Where Ping (and optics) reveals are picked up. Only @wrapMethod (always
// calling the original) and @addField. Nothing is tagged inside these events,
// and no object reference is kept: the hooks hand the entity ID to the tag
// system, which looks the object up again one frame later, outside the vanilla
// callback (crash hardening, 0.1.1). Names checked against the 2.51 bundle.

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
        // Only asked when "Re-tag after EMP" needs it (no game call otherwise).
        this.bhTaggedBeforeAutoTag = BHWantsAutoTagState(this.GetGame()) && this.IsTaggedinFocusMode();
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

public func BHWantsAutoTagState(game: GameInstance) -> Bool {
  let system: ref<TagSystem> = TagSystem.Get(game);
  return IsDefined(system) && system.WantsAutoTagState();
}

public func BHOnNpcPingEffect(npc: ref<NPCPuppet>, instigator: EntityID, isMark: Bool) {
  let game: GameInstance = npc.GetGame();
  let system: ref<TagSystem> = TagSystem.Get(game);
  if !IsDefined(system) || !system.IsEnabled() {
    return;
  }
  let player: ref<PlayerPuppet> = GetPlayer(game);
  if !IsDefined(player) || !(instigator == player.GetEntityID()) {
    return;
  }
  let none: EntityID;
  system.Offer(isMark ? BHIntakeKind.PingMark : BHIntakeKind.NpcPing, npc.GetEntityID(), none);
}

// Device Ping by the player. The PS can forward the action to another device
// (the backdoor access point, or an attached slave when the pinged device's PS
// is not attached to the game), so the pinged device is taken from the
// action's own persistent ID, with the receiving device as the fallback. Only
// IDs are passed on; the tag system checks both entities next frame. NPC Pings
// also send PingDevice actions to the access points, but without an executor;
// those are ignored here.
@wrapMethod(Device)
protected cb func OnActionPing(evt: ref<PingDevice>) -> Bool {
  let executor: wref<GameObject> = evt.GetExecutor();
  let byPlayer: Bool = IsDefined(executor) && executor.IsPlayer();
  if byPlayer {
    BHTrace(this.GetGame(), "Device.OnActionPing by player, before wrapped", this);
  }
  let result: Bool = wrappedMethod(evt);
  if byPlayer {
    let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
    if IsDefined(system) && system.IsEnabled() {
      system.Offer(BHIntakeKind.DevicePing, PersistentID.ExtractEntityID(evt.GetPersistentID()), this.GetEntityID());
    }
  }
  return result;
}

// Network reveal from a Ping link. Scanning sends the same reveal, so the tag
// system accepts it only inside the Ping window.
@wrapMethod(Device)
protected cb func OnRevealDeviceRequest(evt: ref<RevealDeviceRequest>) -> Bool {
  let isPingReveal: Bool = evt.shouldReveal && evt.linkData.isPing && Equals(evt.linkData.linkType, ELinkType.NETWORK);
  if isPingReveal {
    BHTrace(this.GetGame(), "Device.OnRevealDeviceRequest Ping link, before wrapped", this);
  }
  let result: Bool = wrappedMethod(evt);
  if isPingReveal {
    let system: ref<TagSystem> = TagSystem.Get(this.GetGame());
    if IsDefined(system) && system.IsEnabled() {
      let none: EntityID;
      system.Offer(BHIntakeKind.NetworkDevice, this.GetEntityID(), none);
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
  let system: ref<TagSystem> = TagSystem.Get(player.GetGame());
  if !IsDefined(system) || !system.WantsOptics() {
    return;
  }
  let value: Float = GameInstance.GetStatsSystem(player.GetGame())
    .GetStatValue(Cast<StatsObjectID>(player.GetEntityID()), gamedataStatType.HasAutomaticTagging);
  if value > 0.0 {
    system.OfferOptics(objectThatNoticed);
  }
}

// Debug line for the entry of a Ping hook (target class and entity id), written
// before the vanilla method runs so a crash inside it leaves this as the last
// line of the log. With the debug log off no string is built.
public func BHTrace(game: GameInstance, hook: String, obj: wref<GameObject>) {
  let system: ref<TagSystem> = TagSystem.Get(game);
  if IsDefined(system) && system.IsDebug() {
    BHLog(hook + ": " + BHObjectName(obj));
  }
}
