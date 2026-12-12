// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Placeholder: cat petting is not part of v0.1.0.
//
// Plan (DESIGN.md, decision 6): an ArchiveXL-injected quest phase plus a small
// scene that offers "[Pet]" near Nibbles once nibbles_unlocked = 1 and plays the
// game's own synced petting animations (synced__pet_cat__forward__01__player /
// ___cat from q003_08_stout.scene). No vanilla files are replaced and no assets
// from other mods are used, so it stays compatible with "Pet Your Cat".
// Planned settings: petting on/off, a cooldown, purring.
//
// That step needs WolvenKit-authored archive content (archive/pc/mod/) and
// ArchiveXL; the scripts here will only add its settings.

module ApartmentCompanions
