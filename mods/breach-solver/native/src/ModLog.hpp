// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPModLog: generic per-mod log files for the project's mods.
// Appends "<YYYY-MM-DD hh:mm:ss.mmm> <line>\n" to
// <game>\red4ext\logs\cp2077-modding\<mod>.log; creates the folder, writes and
// flushes each line at once, moves the file to <mod>.old.log above about 1 MB.
// Thread-safe, never throws.

#pragma once

#include <string_view>

namespace bsn::modlog
{
// mod: 1-64 characters from [A-Za-z0-9_.-], not starting with '.', no "..".
bool IsValidModName(std::string_view aMod) noexcept;

// Returns false when the name is invalid or the write failed.
bool Write(std::string_view aMod, std::string_view aLine) noexcept;
} // namespace bsn::modlog
