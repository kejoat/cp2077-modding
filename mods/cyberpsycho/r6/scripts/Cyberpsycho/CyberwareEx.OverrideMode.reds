// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Switches Cyberware-EX (soft dependency) to its documented "override mode":
// slot counts are stored per save and changed by script, which the
// Cyberpsycho slot sliders need. The file only declares the module that
// Cyberware-EX looks for (ModuleExists("CyberwareEx.OverrideMode")); it holds
// no code. Without Cyberware-EX installed it does nothing. Installing
// Cyberware-EX's own override add-on as well is harmless (same empty module).

module CyberwareEx.OverrideMode
