// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// C5: skeleton cyberware with "2" / "2Plus" / "2PlusPlus" records.
//
// Vanilla (2.51): with the Technical Ability perk License to Chrome at level 3,
// skeleton cyberware put into a slot is replaced in the slot by its
// sideUpgradeItem ("2" record, boosted stats) while the original stays in the
// inventory, hidden from the ripperdoc lists; unequipping removes the boosted
// copy again (PowerUpCyberwareEffector, EquipmentSystem). So the "2" records
// are the perk bonus, not independent duplicates. A "2" record equipped on its
// own would be deleted by vanilla on unequip, so the only safe target is the
// base record, and only for loose copies (not installed).
//
// The table below is the single place that says, per item, what the
// normalization does (DUPLICATES.md, "C5 normalization targets"). The feature
// is off by default until the owner confirms it.

module LootAndCrafting

enum LACVariantTarget {
  Base = 0,  // loose boosted copies become the normal record
  Keep = 1,  // leave this item alone
}

public class LACC5Entry {
  public let family: String;
  public let label: String;
  public let target: LACVariantTarget;
}

private func LACC5Add(out t: array<ref<LACC5Entry>>, family: String, label: String, target: LACVariantTarget) {
  let e: ref<LACC5Entry> = new LACC5Entry();
  e.family = family;
  e.label = label;
  e.target = target;
  ArrayPush(t, e);
}

// The data: record stem, in-game name, target. Proposed targets, to be
// confirmed by the owner (see DUPLICATES.md).
public func LACC5Table() -> array<ref<LACC5Entry>> {
  let t: array<ref<LACC5Entry>>;
  LACC5Add(t, "AdvancedAgileJoints", "Spring Joints", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedBionicJoints", "Bionic Joints", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedBoneMarrowCells", "Kinetic Frame", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedCompilingSkeleton", "RAM Recoup", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedDenseMarrow", "Dense Marrow", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedEndoskeleton", "Epimorphic Skeleton", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedNeuroMatrix", "Feen-X", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedNoPainNoGain", "Scar Coalescer", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedPainDistributor", "Universal Booster", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedRapidMuscleNurish", "Scarab", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedT1000", "Para Bellum", LACVariantTarget.Base);
  LACC5Add(t, "AdvancedTitaniumInfusedBones", "Titanium Bones", LACVariantTarget.Base);
  LACC5Add(t, "IconicAdvancedT1000", "Rara Avis", LACVariantTarget.Base);
  return t;
}

// Base records whose name does not follow <family><Tier>[Plus|PlusPlus].
public func LACC5ExtraBases() -> array<String> {
  return ["AdvancedNoPainNoGain_Legendary"];
}

// side record -> base record, built once from the table and the records' own
// sideUpgradeItem flats (so renamed side records such as
// AdvancedEndoSkeletonLegendary2 are found too).
public class LACC5Map {
  private let m_sides: array<TweakDBID>;
  private let m_bases: array<TweakDBID>;

  public static func Build() -> ref<LACC5Map> {
    let m: ref<LACC5Map> = new LACC5Map();
    let tiers: array<String> = ["Common", "Uncommon", "Rare", "Epic", "Legendary"];
    let plus: array<String> = ["", "Plus", "PlusPlus"];
    let extras: array<String> = LACC5ExtraBases();
    for e in LACC5Table() {
      if NotEquals(e.target, LACVariantTarget.Base) {
        continue;
      }
      for tier in tiers {
        for p in plus {
          m.Add("Items." + e.family + tier + p);
        }
      }
      for x in extras {
        if StrBeginsWith(x, e.family + "_") {
          m.Add("Items." + x);
        }
      }
    }
    return m;
  }

  private func Add(baseName: String) {
    let base: ref<Item_Record> = TweakDBInterface.GetItemRecord(TDBID.Create(baseName));
    if !IsDefined(base) {
      return;
    }
    let side: wref<Item_Record> = base.SideUpgradeItem();
    if !IsDefined(side) || !TDBID.IsValid(side.GetID()) {
      return;
    }
    ArrayPush(this.m_sides, side.GetID());
    ArrayPush(this.m_bases, base.GetID());
  }

  public func IsSideVariant(rec: TweakDBID) -> Bool {
    return ArrayContains(this.m_sides, rec);
  }

  public func BaseOf(rec: TweakDBID) -> TweakDBID {
    let i: Int32 = ArrayFindFirst(this.m_sides, rec);
    if i < 0 {
      return TDBID.None();
    }
    return this.m_bases[i];
  }

  public func Size() -> Int32 {
    return ArraySize(this.m_sides);
  }
}

// Turns one loose boosted copy into the base record, keeping its stats-shard
// roll (same seed duplication as vanilla's upgrade code).
public func LACNormalizeSkeleton(sys: ref<LACSystem>, player: ref<PlayerPuppet>, id: ItemID) -> Bool {
  let game: GameInstance = player.GetGame();
  let rec: TweakDBID = ItemID.GetTDBID(id);
  let base: TweakDBID = sys.C5().BaseOf(rec);
  if !TDBID.IsValid(base) {
    return false;
  }
  if EquipmentSystem.GetData(player).IsEquipped(id) || RPGManager.IsItemEquipped(player, id) {
    return false; // installed: vanilla owns it (perk boost)
  }
  let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(game);
  let data: wref<gameItemData> = ts.GetItemData(player, id);
  if !IsDefined(data) {
    return false;
  }
  let params: ItemModParams;
  params.itemID = ItemID.FromTDBID(base);
  params.quantity = 1;
  let shardSlot: TweakDBID = t"AttachmentSlots.StatsShardSlot";
  if data.HasPartInSlot(shardSlot) {
    let part: InnerItemData;
    data.GetItemPart(part, shardSlot);
    let shardID: ItemID = ItemID.DuplicateRandomSeedWithOffset(
      InnerItemData.GetItemID(part), InnerItemData.GetStaticData(part).GetID(), 0);
    ArrayPush(params.customPartsToInstall, shardID);
  }
  let newData: ref<gameItemData> = Inventory.CreateItemData(params, player);
  if !IsDefined(newData) || !ts.GiveItemByItemData(player, newData) {
    sys.Debug("normalize failed for " + LACItemName(id));
    return false;
  }
  ts.RemoveItem(player, id, 1);
  sys.Debug("normalized " + LACItemName(id) + " -> " + TDBID.ToStringDEBUG(base));
  return true;
}
