// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Clean-room implementation, written from the game binary itself (2.51, exe
// file version 3.0.88.65183) and the public RED4ext.SDK. How the click path
// was found is documented in DESIGN.md ("Implementation notes v0.2.0").
//
// The hacking minigame's grid logic (gameuiHackingMinigameLogicController) has
// no RTTI functions, and no RTTI function dispatches a pointer event to a
// widget, so the pick cannot be made through RTTI alone. The game's mouse
// click handler for the grid does, in this order:
//   1. Validate(logic, &pos): game controller alive, tutorial whitelist,
//      cell on the active row/column, cell still active (not used)
//   2. a click sound
//   3. Select(logic, &pos): the game controller accepts the pick (buffer,
//      daemons, script callback OnPositionSelected), then the grid UI and the
//      row/column cursor are updated (script callback OnGridCellPressed)
//   4. Hover(logic, -1): refreshes the hover/highlight states
// This file calls 1, 3 and 4 (not the sound). The three functions are found by
// byte signatures that must match exactly once, and only on the exact game
// build the signatures were made for; any mismatch fails closed (no call).
// The signatures also contain every field offset used below (0x438/0x440,
// 0x469, 0x46C on the logic controller; 0x1C4 on the game controller).

#include "BreachInput.hpp"
#include "Pattern.hpp"
#include "Signatures.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/Scripting/IScriptable.hpp>

#include <Windows.h>

#include <mutex>
#include <string_view>
#include <vector>

namespace bsn
{
namespace
{
// Field offsets (2.51), all covered by the signatures above.
constexpr std::size_t kLogicGameControllerWeak = 0x438; // WeakHandle<gameuiHackingMinigameGameController>
constexpr std::size_t kGameGridDimension = 0x1C4;      // uint32 grid size n (n x n)

// Minimum RTTI class sizes (the offsets above must lie inside).
constexpr std::uint32_t kLogicMinSize = 0x470;
constexpr std::uint32_t kGameMinSize = 0x1C8;

// Layout of RED4ext::WeakHandle<T> / Handle<T>.
struct RawWeakHandle
{
    RED4ext::IScriptable* instance;
    RED4ext::RefCnt* refCount;
};

struct Vec2
{
    float x; // row
    float y; // column
};

using ValidateFn = bool (*)(void* aLogic, const Vec2* aPos);
using SelectFn = void (*)(void* aLogic, const Vec2* aPos);
using HoverFn = void (*)(void* aLogic, std::int32_t aIndex);

std::once_flag gInitOnce;
Status gStatus = Status::NotInitialized;
std::string gStatusText = "not initialized";
ValidateFn gValidate = nullptr;
SelectFn gSelect = nullptr;
HoverFn gHover = nullptr;
RED4ext::CClass* gLogicClass = nullptr;
RED4ext::CClass* gGameClass = nullptr;

bool ReadGameFileVersion(std::uint16_t (&aOut)[4]) noexcept
{
    wchar_t path[MAX_PATH * 2] = {};
    const DWORD len = GetModuleFileNameW(nullptr, path, static_cast<DWORD>(std::size(path)));
    if (len == 0 || len >= std::size(path))
        return false;
    DWORD handle = 0;
    const DWORD size = GetFileVersionInfoSizeW(path, &handle);
    if (size == 0)
        return false;
    std::vector<std::uint8_t> data(size);
    if (!GetFileVersionInfoW(path, 0, size, data.data()))
        return false;
    VS_FIXEDFILEINFO* info = nullptr;
    UINT infoLen = 0;
    if (!VerQueryValueW(data.data(), L"\\", reinterpret_cast<void**>(&info), &infoLen) || !info ||
        infoLen < sizeof(VS_FIXEDFILEINFO))
        return false;
    aOut[0] = HIWORD(info->dwFileVersionMS);
    aOut[1] = LOWORD(info->dwFileVersionMS);
    aOut[2] = HIWORD(info->dwFileVersionLS);
    aOut[3] = LOWORD(info->dwFileVersionLS);
    return true;
}

std::string VersionString(const std::uint16_t (&aVer)[4])
{
    return std::to_string(aVer[0]) + "." + std::to_string(aVer[1]) + "." + std::to_string(aVer[2]) + "." +
           std::to_string(aVer[3]);
}

void Fail(Status aStatus, std::string aText)
{
    gStatus = aStatus;
    gStatusText = std::move(aText);
    gValidate = nullptr;
    gSelect = nullptr;
    gHover = nullptr;
}

void Initialize() noexcept
{
    try
    {
        std::uint16_t ver[4] = {};
        if (!ReadGameFileVersion(ver))
        {
            Fail(Status::UnsupportedGameVersion, "game file version unreadable");
            return;
        }
        if (ver[0] != sig::kGameVersion[0] || ver[1] != sig::kGameVersion[1] || ver[2] != sig::kGameVersion[2] ||
            ver[3] != sig::kGameVersion[3])
        {
            Fail(Status::UnsupportedGameVersion,
                 "game " + VersionString(ver) + " is not the supported build " + VersionString(sig::kGameVersion));
            return;
        }

        auto rtti = RED4ext::CRTTISystem::Get();
        gLogicClass = rtti ? rtti->GetClass("gameuiHackingMinigameLogicController") : nullptr;
        gGameClass = rtti ? rtti->GetClass("gameuiHackingMinigameGameController") : nullptr;
        if (!gLogicClass || !gGameClass)
        {
            Fail(Status::TypeNotFound, "RTTI class gameuiHackingMinigame{Logic,Game}Controller missing");
            return;
        }
        if (gLogicClass->size < kLogicMinSize || gGameClass->size < kGameMinSize)
        {
            Fail(Status::TypeNotFound, "RTTI class size smaller than expected");
            return;
        }

        const auto text = GetGameTextSection();
        const auto validate = FindPattern(text, sig::kValidatePattern);
        const auto select = FindPattern(text, sig::kSelectPattern);
        const auto hover = FindPattern(text, sig::kHoverPattern);
        if (validate.size() != 1 || select.size() != 1 || hover.size() != 1)
        {
            Fail(Status::SignatureNotFound, "signature hits: validate " + std::to_string(validate.size()) +
                                                ", select " + std::to_string(select.size()) + ", hover " +
                                                std::to_string(hover.size()) + " (each must be 1)");
            return;
        }
        gValidate = reinterpret_cast<ValidateFn>(validate.front());
        gSelect = reinterpret_cast<SelectFn>(select.front());
        gHover = reinterpret_cast<HoverFn>(hover.front());
        gStatus = Status::Ready;
        gStatusText = "ready (game " + VersionString(ver) + ")";
    }
    catch (...)
    {
        Fail(Status::NotInitialized, "initialization failed");
    }
}

bool IsA(RED4ext::IScriptable* aObject, RED4ext::CClass* aClass) noexcept
{
    if (!aObject || !aClass)
        return false;
    auto type = aObject->GetType();
    return type && type->IsA(aClass);
}
} // namespace

Status GetStatus() noexcept
{
    try
    {
        std::call_once(gInitOnce, Initialize);
    }
    catch (...)
    {
        return Status::NotInitialized;
    }
    return gStatus;
}

std::string GetStatusText()
{
    GetStatus();
    return gStatusText;
}

bool SelectCell(RED4ext::IScriptable* aLogic, std::int32_t aRow, std::int32_t aCol, std::string& aWhy) noexcept
{
    try
    {
        if (GetStatus() != Status::Ready || !gValidate || !gSelect || !gHover)
        {
            aWhy = "not ready: " + gStatusText;
            return false;
        }
        if (!IsA(aLogic, gLogicClass))
        {
            aWhy = "object is not a gameuiHackingMinigameLogicController";
            return false;
        }
        // Peek at the weak handle without taking a reference (no RED4ext::Handle
        // here: its destructor can reach a game function whose SDK hash 2.51's
        // address database lacks). We are on the main thread inside a script
        // call, and Validate/Select below lock the handle themselves.
        auto base = reinterpret_cast<std::uint8_t*>(aLogic);
        const auto& weakGame = *reinterpret_cast<const RawWeakHandle*>(base + kLogicGameControllerWeak);
        RED4ext::IScriptable* game =
            weakGame.refCount && weakGame.refCount->strongRefs > 0 ? weakGame.instance : nullptr;
        if (!game || !IsA(game, gGameClass))
        {
            aWhy = "game controller gone or of an unexpected type";
            return false;
        }
        const auto dim =
            *reinterpret_cast<const std::uint32_t*>(reinterpret_cast<std::uint8_t*>(game) + kGameGridDimension);
        if (dim < 1 || dim > 16)
        {
            aWhy = "unexpected grid size " + std::to_string(dim);
            return false;
        }
        if (aRow < 0 || aCol < 0 || static_cast<std::uint32_t>(aRow) >= dim || static_cast<std::uint32_t>(aCol) >= dim)
        {
            aWhy = "cell out of range";
            return false;
        }
        const Vec2 pos{static_cast<float>(aRow), static_cast<float>(aCol)};
        if (!gValidate(aLogic, &pos))
        {
            aWhy = "the game rejected the cell (not on the active line, used, or whitelist)";
            return false;
        }
        gSelect(aLogic, &pos);
        gHover(aLogic, -1);
        aWhy.clear();
        return true;
    }
    catch (...)
    {
        aWhy = "exception";
        return false;
    }
}
} // namespace bsn
