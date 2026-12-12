// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Hold the tag key to untag. The tag key has no hold event in the game's
// input config, so a press starts a real-time timer in the tag system and a
// release cancels it. The vanilla press runs unchanged and at once, so a short
// press tags or untags exactly as in vanilla.

module BetterHacking

@wrapMethod(FocusModeTaggingSystem)
protected cb func OnActionWithOwner(action: ListenerAction, consumer: ListenerActionConsumer,
    owner: wref<GameObject>) -> Bool {
  if !Equals(ListenerAction.GetName(action), n"TagButton") {
    return wrappedMethod(action, consumer, owner);
  }
  let system: ref<TagSystem> = TagSystem.Get(this.GetGameInstance());
  if !IsDefined(system) {
    return wrappedMethod(action, consumer, owner);
  }
  if ListenerAction.IsButtonJustReleased(action) {
    system.OnTagReleased();
    return wrappedMethod(action, consumer, owner);
  }
  if !ListenerAction.IsButtonJustPressed(action) || !IsDefined(owner) || !this.IsPlayerInFocusMode(owner) {
    return wrappedMethod(action, consumer, owner);
  }
  // Same target lookup as vanilla, done before vanilla toggles the tag.
  if system.IsDebug() {
    BHLog("tag key pressed: scanner target / look-at lookup, before wrapped");
  }
  let target: ref<GameObject> = GameInstance.FindEntityByID(this.GetGameInstance(), this.GetScannerTargetID())
    as GameObject;
  if !IsDefined(target) {
    target = GameInstance.GetTargetingSystem(this.GetGameInstance()).GetLookAtObject(owner, true, true);
  }
  if !IsDefined(target) {
    target = GameInstance.GetTargetingSystem(this.GetGameInstance()).GetLookAtObject(owner, false);
  }
  let wasTagged: Bool = IsDefined(target) && this.IsTagged(target);
  let result: Bool = wrappedMethod(action, consumer, owner);
  system.OnTagPressed(target, wasTagged);
  return result;
}
