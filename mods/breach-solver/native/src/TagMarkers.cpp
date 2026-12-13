// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Clean-room implementation from the game binary (2.51, exe file version
// 3.0.88.65183). The mechanism (atlas size of the Stealth marker pool) was
// first described by TagMarkerAtlasFix (Shaydera, MIT, for 2.50); no code was
// taken from it. Details: breach-solver DESIGN.md, "CPTagMarkers".

#include "TagMarkers.hpp"
#include "Pattern.hpp"
#include "Signatures.hpp"

#include <Windows.h>

#include <cstring>
#include <mutex>

namespace bsn::tagmarkers
{
namespace
{
constexpr float kVanillaAtlas = 1024.0f;
constexpr float kEnlargedAtlas = 2048.0f;
constexpr std::uint32_t kExpectedSlots = 32;

std::mutex gMutex;
Status gStatus = Status::NotInstalled;
std::string gStatusText = "not installed";
std::uint8_t* gWidth = nullptr; // immediates we changed (Active only)
std::uint8_t* gHeight = nullptr;
std::int32_t gSlots = 0;

float ReadFloat(const std::uint8_t* aAt) noexcept
{
    float value = 0.0f;
    std::memcpy(&value, aAt, sizeof(value));
    return value;
}

std::uint32_t ReadU32(const std::uint8_t* aAt) noexcept
{
    std::uint32_t value = 0;
    std::memcpy(&value, aAt, sizeof(value));
    return value;
}

// Writes both atlas immediates (they lie in one 11-byte range) and restores
// the page protection. False if the protection could not be changed.
bool WriteAtlas(std::uint8_t* aWidth, std::uint8_t* aHeight, float aValue) noexcept
{
    std::uint8_t* begin = aWidth < aHeight ? aWidth : aHeight;
    std::uint8_t* end = (aWidth < aHeight ? aHeight : aWidth) + sizeof(float);
    const SIZE_T size = static_cast<SIZE_T>(end - begin);
    DWORD old = 0;
    if (!VirtualProtect(begin, size, PAGE_EXECUTE_READWRITE, &old))
        return false;
    std::memcpy(aWidth, &aValue, sizeof(aValue));
    std::memcpy(aHeight, &aValue, sizeof(aValue));
    DWORD ignored = 0;
    VirtualProtect(begin, size, old, &ignored);
    FlushInstructionCache(GetCurrentProcess(), begin, size);
    return true;
}

void Set(Status aStatus, std::string aText)
{
    gStatus = aStatus;
    gStatusText = std::move(aText);
}
} // namespace

void Install() noexcept
{
    try
    {
        std::lock_guard lock(gMutex);
        if (gStatus != Status::NotInstalled)
            return;

        std::uint16_t ver[4] = {};
        if (!ReadGameFileVersion(ver))
        {
            Set(Status::UnsupportedGame, "off: game file version unreadable");
            return;
        }
        if (ver[0] != sig::kGameVersion[0] || ver[1] != sig::kGameVersion[1] || ver[2] != sig::kGameVersion[2] ||
            ver[3] != sig::kGameVersion[3])
        {
            Set(Status::UnsupportedGame, "off: game " + VersionString(ver) + " is not the supported build " +
                                             VersionString(sig::kGameVersion));
            return;
        }

        const auto hits = FindPattern(GetGameTextSection(), sig::kTagAtlasPattern, 2);
        if (hits.size() != 1)
        {
            Set(Status::NotFound,
                "off: marker pool signature matched " + std::to_string(hits.size()) + " times (must be 1)");
            return;
        }
        auto base = reinterpret_cast<std::uint8_t*>(hits.front());
        auto width = base + sig::kTagAtlasWidthOffset;
        auto height = base + sig::kTagAtlasHeightOffset;
        const auto slots = ReadU32(base + sig::kTagAtlasSlotsOffset);
        const float w = ReadFloat(width);
        const float h = ReadFloat(height);
        if (slots != kExpectedSlots)
        {
            Set(Status::NotFound, "off: marker pool has " + std::to_string(slots) + " slots, expected " +
                                      std::to_string(kExpectedSlots));
            return;
        }
        if (w == kVanillaAtlas && h == kVanillaAtlas)
        {
            if (!WriteAtlas(width, height, kEnlargedAtlas))
            {
                Set(Status::PatchFailed, "off: memory protection could not be changed");
                return;
            }
            gWidth = width;
            gHeight = height;
            gSlots = static_cast<std::int32_t>(slots);
            Set(Status::Active, "active: Stealth marker atlas 1024 -> 2048 px, " + std::to_string(slots) +
                                    " slots (all fit up to 5K)");
            return;
        }
        if (w >= kEnlargedAtlas && h >= kEnlargedAtlas && w <= 8192.0f && h <= 8192.0f)
        {
            gSlots = static_cast<std::int32_t>(slots);
            Set(Status::ActiveByOther, "already enlarged by another mod (" + std::to_string(static_cast<int>(w)) +
                                           " px), left alone; " + std::to_string(slots) + " slots");
            return;
        }
        Set(Status::NotFound, "off: unexpected atlas size " + std::to_string(w) + " x " + std::to_string(h));
    }
    catch (...)
    {
        gStatus = Status::NotFound;
        gStatusText = "off: initialization failed";
    }
}

void Uninstall() noexcept
{
    try
    {
        std::lock_guard lock(gMutex);
        if (gStatus != Status::Active || !gWidth || !gHeight)
            return;
        // Only our own values go back; a later change by someone else stays.
        if (ReadFloat(gWidth) == kEnlargedAtlas && ReadFloat(gHeight) == kEnlargedAtlas)
            WriteAtlas(gWidth, gHeight, kVanillaAtlas);
        gWidth = nullptr;
        gHeight = nullptr;
        gSlots = 0;
        gStatus = Status::NotInstalled;
        gStatusText = "not installed";
    }
    catch (...)
    {
    }
}

Status GetStatus() noexcept
{
    std::lock_guard lock(gMutex);
    return gStatus;
}

std::string GetStatusText() noexcept
{
    try
    {
        std::lock_guard lock(gMutex);
        return gStatusText;
    }
    catch (...)
    {
        return "unavailable";
    }
}

std::int32_t Capacity() noexcept
{
    std::lock_guard lock(gMutex);
    return (gStatus == Status::Active || gStatus == Status::ActiveByOther) ? gSlots : 0;
}
} // namespace bsn::tagmarkers
