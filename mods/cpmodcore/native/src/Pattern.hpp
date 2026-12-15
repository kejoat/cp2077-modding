// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Byte-pattern scan over the game's .text section. Patterns are written as
// "40 53 ?? 48" (hex bytes, "??" = any byte).

#pragma once

#include <cstddef>
#include <cstdint>
#include <string>
#include <string_view>
#include <vector>

namespace cpmc
{
struct Section
{
    const std::uint8_t* begin = nullptr;
    std::size_t size = 0;
};

// The .text section of a mapped PE image (or of the main executable); empty on failure.
Section GetTextSection(const void* aImageBase) noexcept;
Section GetGameTextSection() noexcept;

// All matches of the pattern in the section (at most maxHits).
std::vector<std::uintptr_t> FindPattern(const Section& aSection, std::string_view aPattern,
                                        std::size_t aMaxHits = 4) noexcept;

// File version of the running game executable (bin/x64/Cyberpunk2077.exe), e.g. 3.0.88.65183.
bool ReadGameFileVersion(std::uint16_t (&aOut)[4]) noexcept;
std::string VersionString(const std::uint16_t (&aVer)[4]);
} // namespace cpmc
