// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Scrap yield (0.4.0, owner item 7, issue #12): components from disassembly in
// percent of vanilla (slider, default 50 %).
//
// Wrapped vanilla function: CraftingSystem.GetDisassemblyResultItems, which
// both the disassembly itself (CraftingSystem.DisassembleItem gives exactly
// this list) and the screens' preview (calledFromUI) read. After vanilla, every
// entry that is a crafting component (item type Gen_CraftingMaterial: item and
// quickhack components) gets LACScrapYield(quantity, slider): rounded, at least
// 1. Retrievable parts and other results are untouched. One pass over the
// result list (a handful of entries); no settings writes.

module LootAndCrafting

@wrapMethod(CraftingSystem)
public const final func GetDisassemblyResultItems(target: wref<GameObject>, itemID: ItemID, amount: Int32, restoredAttachments: script_ref<array<ItemAttachments>>, opt calledFromUI: Bool) -> array<IngredientData> {
  let result: array<IngredientData> = wrappedMethod(target, itemID, amount, restoredAttachments, calledFromUI);
  let s: ref<LACSettings> = LACSettingsNow();
  if !IsDefined(s) || s.scrapYield >= 100 {
    return result;
  }
  let i: Int32 = 0;
  while i < ArraySize(result) {
    let rec: wref<Item_Record> = result[i].id;
    if IsDefined(rec) && IsDefined(rec.ItemType()) && Equals(rec.ItemType().Type(), gamedataItemType.Gen_CraftingMaterial) {
      result[i].quantity = LACScrapYield(result[i].quantity, s.scrapYield);
    }
    i += 1;
  }
  return result;
}
