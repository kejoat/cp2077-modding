// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The hand marker over Nibbles (0.2.8, issue #147), like the iguana's.
//
// What draws the iguana's hand (vanilla mws_wat_02.scene, checked offline on
// 2.51): its "Pet" choice node is attached to the world and has mappin
// parameters (locationType Interaction, MappinUISettings.SceneDialogObject-
// Settings). The scene system registers a world mappin of class
// gamemappinsInteractionMappin for it. The HUD's WorldMappinsContainer-
// Controller gives such a mappin the default mappin widget
// (default_mappin.inkwidget, QuestMappinController) with the spawn profile
// ShortRange and the runtime profile WorldMappinUIProfile.Interaction.
// QuestMappinController.UpdateIcon draws the mappin's icon record (the
// choice's caption icon, ChoiceIcons.GiveTakeIcon = the hand), and
// ComputeRootState gives a quest-important interaction mappin the "Quest"
// state (yellow).
//
// Scripts cannot set the icon record of an interaction mappin, so the mod
// registers its own mappin on the cat (MappinSystem.RegisterMappinWithObject,
// Mappins.InteractionMappinDefinition, attached to the cat's UI slot
// "UI_Interaction" on its head bone) and marks it with its own script data.
// Three wraps draw it like the iguana's: the same widget and profiles, the
// same hand icon, the "Quest" state. Every other mappin passes through
// unchanged.

module ApartmentCompanions

// Marks our mappin; carries nothing else.
public class ApcoPetMarkerData extends MappinScriptData {}

public abstract class ApcoPetMarker {
  // The iguana's icon record (choice_ui_icon.tweak: mappin_icons.inkatlas, part GiveTake).
  public static func Icon() -> TweakDBID {
    return t"ChoiceIcons.GiveTakeIcon";
  }

  // The cat's UI slot on its head bone (q003_nibbles.ent, UI_Slots).
  public static func Slot() -> CName {
    return n"UI_Interaction";
  }

  // Height above the head slot.
  public static func Offset() -> Vector3 {
    return Vector3(0.0, 0.0, 0.25);
  }

  public static func IsOurs(mappin: wref<IMappin>) -> Bool {
    if !IsDefined(mappin) {
      return false;
    }
    let data: ref<ApcoPetMarkerData> = mappin.GetScriptData() as ApcoPetMarkerData;
    return IsDefined(data);
  }

  public static func Register(cat: ref<GameObject>) -> NewMappinID {
    let data: MappinData;
    data.mappinType = t"Mappins.InteractionMappinDefinition";
    data.variant = gamedataMappinVariant.DefaultInteractionVariant;
    data.active = true;
    data.visibleThroughWalls = false;
    data.scriptData = new ApcoPetMarkerData();
    let ms: ref<MappinSystem> = GameInstance.GetMappinSystem(cat.GetGame());
    let id: NewMappinID = ms.RegisterMappinWithObject(data, cat, ApcoPetMarker.Slot(), ApcoPetMarker.Offset());
    if id.value != 0ul {
      ms.SetMappinActive(id, true);
    }
    return id;
  }

  public static func Unregister(game: GameInstance, id: NewMappinID) {
    if id.value == 0ul {
      return;
    }
    GameInstance.GetMappinSystem(game).UnregisterMappin(id);
  }
}

// The widget and profiles of the iguana's interaction mappin.
@wrapMethod(WorldMappinsContainerController)
public func CreateMappinUIProfile(mappin: wref<IMappin>, mappinVariant: gamedataMappinVariant, customData: ref<MappinControllerCustomData>) -> MappinUIProfile {
  if ApcoPetMarker.IsOurs(mappin) {
    return MappinUIProfile.Create(r"base\\gameplay\\gui\\widgets\\mappins\\quest\\default_mappin.inkwidget", t"MappinUISpawnProfile.ShortRange", t"WorldMappinUIProfile.Interaction");
  }
  return wrappedMethod(mappin, mappinVariant, customData);
}

// Set once per widget: UpdateIcon runs on every update, and requesting the
// image again each time is not needed.
@addField(QuestMappinController)
private let m_apcoHandSet: Bool;

// The hand icon instead of the variant's icon.
@wrapMethod(QuestMappinController)
protected func UpdateIcon() {
  if ApcoPetMarker.IsOurs(this.m_mappin) {
    if !this.m_apcoHandSet {
      this.m_apcoHandSet = true;
      this.SetTexture(this.iconWidget, ApcoPetMarker.Icon());
      inkWidgetRef.SetOpacity(this.iconWidget, 1.0);
      inkWidgetRef.SetScale(this.iconWidget, Vector2(1.0, 1.0));
    }
    return;
  }
  this.m_apcoHandSet = false;
  wrappedMethod();
}

// Yellow, like a quest-important interaction mappin.
@wrapMethod(QuestMappinController)
private func ComputeRootState() -> CName {
  if ApcoPetMarker.IsOurs(this.m_mappin) {
    return n"Quest";
  }
  return wrappedMethod();
}
