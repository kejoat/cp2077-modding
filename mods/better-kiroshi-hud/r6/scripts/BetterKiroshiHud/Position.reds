// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// "Lower the bar". How the game places the bar (read from the game's files and
// its native HUD code, 2.50; the same code exists in 2.51):
//
// - The bar is drawn in a window of its own (useSeparateWindow of the entry
//   "staminabar" in prototype_hud.inkhud). That window is only a canvas for a
//   texture. On screen there is a picture of it: an inkImage named like the
//   entry, in the main HUD window. Only this picture has a place on screen.
// - On every HUD update the game sets the picture's size, texture, visibility
//   and (top left mode) margin, and the translation of the bar's root. That is
//   why moving the root or the window never had an effect. It does not write
//   the picture's translation.
// - The game option for a centred stamina bar (CenterStamina) decides the
//   place when the HUD is built: on = slot BottomCenter with the layout in
//   slotParams (bottom margin 715), off = top left with margins 70/250.
//
// So the picture is translated. The value is absolute: nothing adds up and 0 is
// the game's place. The game still hides and shows the picture. Codeware gives
// access to the HUD window; without it, or if the picture is not found, nothing
// is changed and the bar stays in the game's place.

module BetterKiroshiHud

@if(ModuleExists("Codeware"))
func BKHHasCodeware() -> Bool = true;

@if(!ModuleExists("Codeware"))
func BKHHasCodeware() -> Bool = false;

// The picture of the bar in the main HUD window.
@if(ModuleExists("Codeware"))
func BKHFindPicture(s: ref<BKHSettings>) -> ref<inkImage> {
  let ink: ref<inkSystem> = GameInstance.GetInkSystem();
  if !IsDefined(ink) {
    return null;
  }
  let names: String = "";
  let layer: ref<inkLayerWrapper> = ink.GetLayer(n"inkHUDLayer");
  let picture: ref<inkImage>;
  if IsDefined(layer) {
    picture = BKHFindPictureIn(layer.GetVirtualWindow(), 0);
  }
  if IsDefined(picture) {
    return picture;
  }
  let layers: array<ref<inkLayerWrapper>> = ink.GetLayers();
  let i: Int32 = 0;
  while i < ArraySize(layers) {
    if IsDefined(layers[i]) {
      picture = BKHFindPictureIn(layers[i].GetVirtualWindow(), 0);
      if IsDefined(picture) {
        return picture;
      }
      names += " " + NameToString(layers[i].GetLayerName());
    }
    i += 1;
  }
  BKHDebug(s, "position: no picture of the bar in the layers" + names);
  return null;
}

@if(!ModuleExists("Codeware"))
func BKHFindPicture(s: ref<BKHSettings>) -> ref<inkImage> {
  return null;
}

func BKHFindPictureIn(parent: ref<inkCompoundWidget>, depth: Int32) -> ref<inkImage> {
  if !IsDefined(parent) || depth > 8 {
    return null;
  }
  let count: Int32 = parent.GetNumChildren();
  let i: Int32 = 0;
  while i < count {
    let child: ref<inkWidget> = parent.GetWidgetByIndex(i);
    if IsDefined(child) {
      let picture: ref<inkImage> = child as inkImage;
      if IsDefined(picture) && Equals(picture.GetName(), n"staminabar") {
        return picture;
      }
      picture = BKHFindPictureIn(child as inkCompoundWidget, depth + 1);
      if IsDefined(picture) {
        return picture;
      }
    }
    i += 1;
  }
  return null;
}

@addField(StaminabarWidgetGameController)
private let m_bkhPicture: wref<inkImage>;

@addField(StaminabarWidgetGameController)
private let m_bkhMoves: Int32;

// Puts the picture where the setting wants it. With report on it looks for the
// picture if it is not known yet and always logs. Returns false without one.
@addMethod(StaminabarWidgetGameController)
private final func BKHPlaceBar(s: ref<BKHSettings>, reason: String, report: Bool) -> Bool {
  let picture: ref<inkImage> = this.m_bkhPicture;
  if !IsDefined(picture) {
    if !report {
      return false;
    }
    if !BKHHasCodeware() {
      BKHDebug(s, "position (" + reason + "): not moved, Lower the bar needs Codeware");
      return false;
    }
    picture = BKHFindPicture(s);
    if !IsDefined(picture) {
      BKHDebug(s, "position (" + reason + "): not moved, the bar stays in the game's place");
      return false;
    }
    this.m_bkhPicture = picture;
  }
  let shift: Float = Cast<Float>(s.staminaBarLower);
  let old: Vector2 = picture.GetTranslation();
  let move: Bool = AbsF(old.Y - shift) > 0.01;
  if move {
    picture.SetTranslation(old.X, shift);
    this.m_bkhMoves += 1;
  }
  // The cap only matters if something keeps putting the picture back.
  if s.debugLog && (report || (move && this.m_bkhMoves <= 20)) {
    let place: Vector2 = WidgetUtils.LocalToGlobal(picture);
    BKHLog("position (" + reason + "): lower=" + IntToString(s.staminaBarLower) + " shift " + FloatToString(old.Y) + " -> "
      + FloatToString(shift) + ", screen y=" + FloatToString(place.Y) + ", picture visible=" + ToString(picture.IsVisible()));
  }
  return true;
}

// On attach and after a settings change, then once more a second later (the
// HUD lays itself out in between). Looks again while there is no picture yet.
@addMethod(StaminabarWidgetGameController)
public final func BKHApplyPosition(reason: String, checks: Int32) -> Void {
  if !IsDefined(this.m_playerPuppet) {
    return;
  }
  let game: GameInstance = this.m_playerPuppet.GetGame();
  let sys: ref<BKHSystem> = BKHSystem.Get(game);
  if !IsDefined(sys) {
    return;
  }
  let placed: Bool = this.BKHPlaceBar(sys.GetSettings(), reason, true);
  let left: Int32 = placed ? Min(checks, 1) : checks;
  if left > 0 && BKHHasCodeware() {
    let check: ref<BKHPositionCheck> = new BKHPositionCheck();
    check.bar = this;
    check.reason = reason;
    check.checks = placed ? 0 : left - 1;
    GameInstance.GetDelaySystem(game).DelayCallback(check, 1.0, false);
  }
}

public class BKHPositionCheck extends DelayCallback {
  public let bar: wref<StaminabarWidgetGameController>;
  public let reason: String;
  public let checks: Int32;

  public func Call() {
    let bar: ref<StaminabarWidgetGameController> = this.bar;
    if IsDefined(bar) {
      bar.BKHApplyPosition(StrEndsWith(this.reason, " later") ? this.reason : this.reason + ", 1 s later", this.checks);
    }
  }
}
