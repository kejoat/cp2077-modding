// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Every RED4ext.SDK address hash this DLL can request, and how each one is
// resolved. native/check-addresses.py parses the three lists below, scans the
// built DLL for the SDK's hash constants and fails the build when the DLL
// contains a hash that is not listed here, or when a LOADER hash is missing
// from the game's cyberpunk2077_addresses.json (or points into the wrong
// section). Keep one entry per line: the check reads them with a regex.
//
// LOADER:  asked from RED4ext (RED4ext_ResolveAddress). All of them are checked
//          at plugin load (Preflight); if one is missing, the plugin unloads
//          itself before it registers anything or adds its scripts.
//          Kind: Func (must point into .text), Ptr (data), Vtbl (vtable).
// VTABLE:  CClass virtual functions that the SDK forwards to the game by hash.
//          Served from the vtable of the game's own IScriptable class object
//          (slot offset given), never from RED4ext. In 2.51 three of these SDK
//          hashes are wrong or missing (sub_80, sub_88 missing; Unserialize
//          points into .rdata), the vtable is right on every game version.
// STUB:    allocator error paths whose 2.51 hash is missing. Served by local
//          fail-soft stubs: Free leaks the block, OOM returns an empty result
//          (the SDK callers then return nullptr, which we handle).
// OWN:     game addresses the plugin uses directly (not through the SDK), with
//          the hash value, because RED4ext.SDK 1.1.0 has no constant for them.
//          Asked from RED4ext and preflighted exactly like LOADER hashes; the
//          build check verifies them against the database too. Kind Vtbl must
//          point into .rdata, Ptr outside .text. They build native static
//          functions the way the game does (see Main.cpp, CreateStaticNative).
// RADIO:   like OWN, but optional (CPRadio only, see below): preflighted
//          separately, a missing one disables CPRadio instead of the plugin.

#pragma once

#include <cstdint>
#include <string>

// clang-format off
#define CPMC_LOADER_HASHES(X)               \
    X(CRTTISystem_Get, Func)               \
    X(CRTTIRegistrator_RTTIAsyncId, Ptr)   \
    X(CNamePool_AddCstr, Func)             \
    X(CNamePool_Get, Func)                 \
    X(CString_ctor_str, Func)              \
    X(CString_dtor, Func)                  \
    X(DynArray_Realloc, Func)              \
    X(OpcodeHandlers, Ptr)                 \
    X(CClassFunction_ctor, Func)           \
    X(Memory_Vault, Ptr)                   \
    X(Memory_Vault_Alloc, Func)            \
    X(Memory_Vault_AllocAligned, Func)     \
    X(Memory_Vault_Realloc, Func)          \
    X(Memory_Vault_ReallocAligned, Func)   \
    X(Memory_Vault_Unk1, Func)

#define CPMC_VTABLE_ROUTES(X)               \
    X(CClass_Unserialize, 0x60)            \
    X(CClass_ToString, 0x68)               \
    X(CClass_sub_80, 0x80)                 \
    X(CClass_sub_88, 0x88)                 \
    X(CClass_sub_90, 0x90)                 \
    X(CClass_sub_98, 0x98)                 \
    X(CClass_sub_A0, 0xA0)                 \
    X(CClass_sub_B0, 0xB0)                 \
    X(CClass_sub_C0, 0xC0)                 \
    X(CClass_GetMaxAlignment, 0xC8)        \
    X(CClass_sub_D0, 0xD0)

#define CPMC_STUB_ROUTES(X)                 \
    X(Memory_Vault_Free)                   \
    X(Memory_PoolStorage_OOM)

// rtti::Function::Function(this, fullName, shortName, flags): base constructor
// rtti::NativeClassStaticFunction vtable (the game's static-native object type)
// count of native handlers registered after the 255 opcode handlers
#define CPMC_OWN_HASHES(X)                                 \
    X(RttiFunction_ctor, 3595897725, Func)                \
    X(NativeStaticFunction_vtbl, 3646229589, Vtbl)        \
    X(NativeHandlerCount, 4107604748, Ptr)

// RADIO: Audiokinetic Wwise sound engine functions (linked statically into the
// game) used by the CPRadio natives (Radio.cpp). Optional: when one is missing
// or outside .text, only CPRadio is disabled (its natives then report
// "unavailable"); the rest of the plugin loads as usual. The last field is the
// function's MSVC decorated name. RED4ext's address database stores the
// SHA-256 of that name as the entry's "secondary hash", and check-addresses.py
// verifies it, so each hash is known to be exactly this function with exactly
// this signature (a Wwise update that changes a signature changes the name,
// hence the hash: the entry goes missing and CPRadio switches itself off).
#define CPMC_RADIO_HASHES(X)                                                                                        \
    X(Wwise_PostEvent, 2586650354, Func,                                                                           \
      "?PostEvent@SoundEngine@AK@@YAII_KIP6AXW4AkCallbackType@@PEAUAkCallbackInfo@@@ZPEAXIPEAUAkExternalSourceInfo@@I@Z") \
    X(Wwise_SeekOnEvent, 63640013, Func, "?SeekOnEvent@SoundEngine@AK@@YA?AW4AKRESULT@@I_KH_NI@Z")               \
    X(Wwise_GetSourcePlayPosition, 4166718949, Func, "?GetSourcePlayPosition@SoundEngine@AK@@YA?AW4AKRESULT@@IPEAH_N@Z") \
    X(Wwise_GetIDFromString, 1161105019, Func, "?GetIDFromString@SoundEngine@AK@@YAIPEBD@Z")
// clang-format on

namespace cpmc::addr
{
// Checks every LOADER hash against RED4ext's address database (no dialog, no
// termination). Returns false and a readable list of problems when one is
// missing or points into the wrong section.
bool Preflight(std::string& aProblems) noexcept;

// Remembers the vtable of a game class object (the game's IScriptable class)
// as the source for the VTABLE routes. Ignored unless the vtable lies in the
// game image. Until it is set, VTABLE routes fall back to RED4ext's entry when
// that points into .text, and otherwise to a stub returning 0/false.
void SetClassVtableSource(const void* aGameClassObject) noexcept;
bool HasClassVtableSource() noexcept;

// Compares the VTABLE routes with RED4ext's database where both exist.
// Informational (one line for the log).
std::string SelfTest() noexcept;

// True when aAddress lies in the game executable's .text section / image.
bool InGameText(std::uintptr_t aAddress) noexcept;
bool InGameImage(std::uintptr_t aAddress) noexcept;

// Number of times a STUB route ran (should stay 0).
std::uint32_t StubHits() noexcept;

// Address of an OWN hash (Addresses.hpp), 0 when it is not on that list or
// RED4ext cannot resolve it. Only valid after Preflight passed.
enum class Own : std::uint32_t
{
#define CPMC_OWN_ENUM(aName, aValue, aKind) aName = aValue##u,
    CPMC_OWN_HASHES(CPMC_OWN_ENUM)
#undef CPMC_OWN_ENUM
};
std::uintptr_t ResolveOwn(Own aHash) noexcept;

// RADIO hashes (optional group, see CPMC_RADIO_HASHES). PreflightRadio checks
// all of them without side effects; ResolveRadio returns 0 for a missing one.
enum class Radio : std::uint32_t
{
#define CPMC_RADIO_ENUM(aName, aValue, aKind, aDecorated) aName = aValue##u,
    CPMC_RADIO_HASHES(CPMC_RADIO_ENUM)
#undef CPMC_RADIO_ENUM
};
bool PreflightRadio(std::string& aProblems) noexcept;
std::uintptr_t ResolveRadio(Radio aHash) noexcept;

// Optional sink for warnings from the resolver (set by Main.cpp).
using LogSink = void (*)(const char* aText);
void SetLogSink(LogSink aSink) noexcept;
} // namespace cpmc::addr
