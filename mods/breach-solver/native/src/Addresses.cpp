// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The address resolver for every RED4ext.SDK call in this DLL (see
// AddressResolver.hpp for why it exists, Addresses.hpp for the lists).

#include "Addresses.hpp"
#include "ModLog.hpp"
#include "Pattern.hpp"

#include <RED4ext/Detail/AddressHashes.hpp>
#include <RED4ext/Memory/Allocators.hpp>

#include <Windows.h>

#include <atomic>
#include <cstdio>
#include <string>

namespace bsn::addr
{
namespace
{
namespace H = RED4ext::Detail::AddressHashes;

enum class Kind
{
    Func,
    Ptr,
    Vtbl
};

struct LoaderEntry
{
    std::uint32_t hash;
    const char* name;
    Kind kind;
};

struct VtableEntry
{
    std::uint32_t hash;
    const char* name;
    std::uint32_t slotOffset;
};

struct StubEntry
{
    std::uint32_t hash;
    const char* name;
};

#define BSN_LOADER_ENTRY(aName, aKind) {H::aName, #aName, Kind::aKind},
#define BSN_VTABLE_ENTRY(aName, aSlot) {H::aName, #aName, aSlot},
#define BSN_STUB_ENTRY(aName) {H::aName, #aName},
#define BSN_OWN_ENTRY(aName, aValue, aKind) {aValue##u, #aName, Kind::aKind},
#define BSN_RADIO_ENTRY(aName, aValue, aKind, aDecorated) {aValue##u, #aName, Kind::aKind},
constexpr LoaderEntry kLoader[] = {BSN_LOADER_HASHES(BSN_LOADER_ENTRY)};
constexpr LoaderEntry kOwn[] = {BSN_OWN_HASHES(BSN_OWN_ENTRY)};
constexpr LoaderEntry kRadio[] = {BSN_RADIO_HASHES(BSN_RADIO_ENTRY)};
#undef BSN_RADIO_ENTRY
constexpr VtableEntry kVtable[] = {BSN_VTABLE_ROUTES(BSN_VTABLE_ENTRY)};
constexpr StubEntry kStubs[] = {BSN_STUB_ROUTES(BSN_STUB_ENTRY)};
#undef BSN_LOADER_ENTRY
#undef BSN_VTABLE_ENTRY
#undef BSN_STUB_ENTRY
#undef BSN_OWN_ENTRY

std::atomic<LogSink> gSink{nullptr};
std::atomic<const std::uintptr_t*> gClassVtable{nullptr};
std::atomic<std::uint32_t> gStubHits{0};

void Warn(const std::string& aText) noexcept
{
    try
    {
        modlog::Write("BreachSolverNative", aText);
        if (auto sink = gSink.load())
            sink(aText.c_str());
    }
    catch (...)
    {
    }
}

std::string Hex(std::uint32_t aValue)
{
    char buf[16] = {};
    std::snprintf(buf, sizeof(buf), "0x%08X", aValue);
    return buf;
}

// ---- game image ----

struct Image
{
    std::uintptr_t begin = 0;
    std::uintptr_t end = 0;
    std::uintptr_t textBegin = 0;
    std::uintptr_t textEnd = 0;
};

const Image& GameImage() noexcept
{
    static const Image image = []
    {
        Image result;
        const auto base = reinterpret_cast<const std::uint8_t*>(GetModuleHandleW(nullptr));
        if (!base)
            return result;
        const auto dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
        if (dos->e_magic != IMAGE_DOS_SIGNATURE)
            return result;
        const auto nt = reinterpret_cast<const IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
        if (nt->Signature != IMAGE_NT_SIGNATURE)
            return result;
        result.begin = reinterpret_cast<std::uintptr_t>(base);
        result.end = result.begin + nt->OptionalHeader.SizeOfImage;
        const auto text = GetTextSection(base);
        result.textBegin = reinterpret_cast<std::uintptr_t>(text.begin);
        result.textEnd = result.textBegin + text.size;
        return result;
    }();
    return image;
}

// ---- RED4ext's resolver (no dialog: returns 0 for an unknown hash) ----

using LoaderResolveFn = std::uintptr_t (*)(std::uint32_t);

LoaderResolveFn LoaderResolver() noexcept
{
    static const LoaderResolveFn fn = []() -> LoaderResolveFn
    {
        const HMODULE module = GetModuleHandleW(L"RED4ext.dll");
        if (!module)
            return nullptr;
        return reinterpret_cast<LoaderResolveFn>(GetProcAddress(module, "RED4ext_ResolveAddress"));
    }();
    return fn;
}

std::uintptr_t LoaderResolve(std::uint32_t aHash) noexcept
{
    const auto fn = LoaderResolver();
    return fn ? fn(aHash) : 0;
}

bool KindMatches(Kind aKind, std::uintptr_t aAddress) noexcept
{
    return aKind == Kind::Func ? InGameText(aAddress) : InGameImage(aAddress);
}

// Stricter for OWN entries: data and vtables must not lie in .text.
bool OwnKindMatches(Kind aKind, std::uintptr_t aAddress) noexcept
{
    return aKind == Kind::Func ? InGameText(aAddress) : InGameImage(aAddress) && !InGameText(aAddress);
}

const LoaderEntry* FindOwn(std::uint32_t aHash) noexcept
{
    for (const auto& entry : kOwn)
        if (entry.hash == aHash)
            return &entry;
    return nullptr;
}

// ---- stubs ----

__declspec(noinline) std::uint64_t ZeroStub() noexcept
{
    gStubHits.fetch_add(1);
    return 0;
}

__declspec(noinline) void FreeStub(void*, RED4ext::Memory::AllocationResult&) noexcept
{
    gStubHits.fetch_add(1); // leaks the block instead of calling an unknown game function
}

__declspec(noinline) RED4ext::Memory::AllocationResult OomStub(RED4ext::Memory::PoolStorage*, std::uint64_t,
                                                               std::uint32_t) noexcept
{
    gStubHits.fetch_add(1);
    return {};
}

std::uintptr_t StubFor(std::uint32_t aHash) noexcept
{
    if (aHash == H::Memory_Vault_Free)
        return reinterpret_cast<std::uintptr_t>(&FreeStub);
    if (aHash == H::Memory_PoolStorage_OOM)
        return reinterpret_cast<std::uintptr_t>(&OomStub);
    return reinterpret_cast<std::uintptr_t>(&ZeroStub);
}

const VtableEntry* FindVtable(std::uint32_t aHash) noexcept
{
    for (const auto& entry : kVtable)
        if (entry.hash == aHash)
            return &entry;
    return nullptr;
}

const StubEntry* FindStub(std::uint32_t aHash) noexcept
{
    for (const auto& entry : kStubs)
        if (entry.hash == aHash)
            return &entry;
    return nullptr;
}

const LoaderEntry* FindLoader(std::uint32_t aHash) noexcept
{
    for (const auto& entry : kLoader)
        if (entry.hash == aHash)
            return &entry;
    return nullptr;
}

std::uintptr_t FromClassVtable(std::uint32_t aSlotOffset) noexcept
{
    const auto vtbl = gClassVtable.load();
    if (!vtbl)
        return 0;
    const auto fn = vtbl[aSlotOffset / sizeof(std::uintptr_t)];
    return InGameText(fn) ? fn : 0;
}

[[noreturn]] void Fatal(std::uint32_t aHash) noexcept
{
    const std::string text = "BreachSolverNative could not resolve the RED4ext.SDK address hash " +
                             std::to_string(aHash) + " (" + Hex(aHash) +
                             "). The build-time address check should have caught this; please report it.\n"
                             "Workaround: remove red4ext\\plugins\\BreachSolverNative from the game folder.";
    Warn(text);
    const std::wstring wide(text.begin(), text.end()); // ASCII only
    MessageBoxW(nullptr, wide.c_str(), L"BreachSolverNative: Address Resolver", MB_ICONERROR | MB_OK);
    TerminateProcess(GetCurrentProcess(), 1);
    for (;;)
        Sleep(INFINITE);
}
} // namespace

bool InGameText(std::uintptr_t aAddress) noexcept
{
    const auto& image = GameImage();
    return aAddress >= image.textBegin && aAddress < image.textEnd;
}

bool InGameImage(std::uintptr_t aAddress) noexcept
{
    const auto& image = GameImage();
    return aAddress >= image.begin && aAddress < image.end;
}

std::uint32_t StubHits() noexcept
{
    return gStubHits.load();
}

void SetLogSink(LogSink aSink) noexcept
{
    gSink.store(aSink);
}

void SetClassVtableSource(const void* aGameClassObject) noexcept
{
    if (!aGameClassObject || gClassVtable.load())
        return;
    const auto vtbl = *static_cast<const std::uintptr_t* const*>(aGameClassObject);
    if (InGameImage(reinterpret_cast<std::uintptr_t>(vtbl)) && !InGameText(reinterpret_cast<std::uintptr_t>(vtbl)))
        gClassVtable.store(vtbl);
}

bool HasClassVtableSource() noexcept
{
    return gClassVtable.load() != nullptr;
}

bool Preflight(std::string& aProblems) noexcept
{
    try
    {
        aProblems.clear();
        if (!LoaderResolver())
        {
            aProblems = "RED4ext.dll or its RED4ext_ResolveAddress export not found";
            return false;
        }
        for (const auto& entry : kLoader)
        {
            const auto address = LoaderResolve(entry.hash);
            if (address == 0)
                aProblems += std::string(aProblems.empty() ? "" : ", ") + entry.name + " missing";
            else if (!KindMatches(entry.kind, address))
                aProblems += std::string(aProblems.empty() ? "" : ", ") + entry.name + " outside its section";
        }
        for (const auto& entry : kOwn)
        {
            const auto address = LoaderResolve(entry.hash);
            if (address == 0)
                aProblems += std::string(aProblems.empty() ? "" : ", ") + entry.name + " missing";
            else if (!OwnKindMatches(entry.kind, address))
                aProblems += std::string(aProblems.empty() ? "" : ", ") + entry.name + " outside its section";
        }
        return aProblems.empty();
    }
    catch (...)
    {
        aProblems = "preflight failed";
        return false;
    }
}

std::uintptr_t ResolveOwn(Own aHash) noexcept
{
    const auto entry = FindOwn(static_cast<std::uint32_t>(aHash));
    if (!entry)
        return 0;
    const auto address = LoaderResolve(entry->hash);
    return address && OwnKindMatches(entry->kind, address) ? address : 0;
}

bool PreflightRadio(std::string& aProblems) noexcept
{
    try
    {
        aProblems.clear();
        if (!LoaderResolver())
        {
            aProblems = "RED4ext_ResolveAddress not found";
            return false;
        }
        for (const auto& entry : kRadio)
        {
            const auto address = LoaderResolve(entry.hash);
            if (address == 0)
                aProblems += std::string(aProblems.empty() ? "" : ", ") + entry.name + " missing";
            else if (!OwnKindMatches(entry.kind, address))
                aProblems += std::string(aProblems.empty() ? "" : ", ") + entry.name + " outside its section";
        }
        return aProblems.empty();
    }
    catch (...)
    {
        aProblems = "radio preflight failed";
        return false;
    }
}

std::uintptr_t ResolveRadio(Radio aHash) noexcept
{
    for (const auto& entry : kRadio)
    {
        if (entry.hash != static_cast<std::uint32_t>(aHash))
            continue;
        const auto address = LoaderResolve(entry.hash);
        return address && OwnKindMatches(entry.kind, address) ? address : 0;
    }
    return 0;
}

std::string SelfTest() noexcept
{
    try
    {
        if (!gClassVtable.load())
            return "class vtable source not set";
        int same = 0;
        int compared = 0;
        std::string differ;
        std::string notInDb;
        for (const auto& entry : kVtable)
        {
            const auto fromVtable = FromClassVtable(entry.slotOffset);
            const auto fromDb = LoaderResolve(entry.hash);
            if (fromDb == 0 || !InGameText(fromDb))
            {
                notInDb += std::string(notInDb.empty() ? "" : ",") + entry.name;
                continue;
            }
            ++compared;
            if (fromVtable == fromDb)
                ++same;
            else
                differ += std::string(differ.empty() ? "" : ",") + entry.name;
        }
        return "vtable routes agree with the address DB: " + std::to_string(same) + "/" + std::to_string(compared) +
               (differ.empty() ? "" : " (differ: " + differ + ")") +
               (notInDb.empty() ? "" : "; served only from the vtable: " + notInDb);
    }
    catch (...)
    {
        return "self test failed";
    }
}
} // namespace bsn::addr

std::uintptr_t RED4ext::Detail::AddressResolverOverride<std::uint32_t>::Resolve(std::uint32_t aHash)
{
    using namespace bsn::addr;

    if (const auto entry = FindVtable(aHash))
    {
        if (const auto address = FromClassVtable(entry->slotOffset))
            return address;
        const auto address = LoaderResolve(aHash);
        if (InGameText(address))
            return address;
        Warn(std::string("CClass forwarder ") + entry->name + " unresolvable, using a stub that returns 0");
        return StubFor(0);
    }

    if (FindStub(aHash))
        return StubFor(aHash);

    if (!FindLoader(aHash))
        Warn("address hash " + std::to_string(aHash) + " is not on the checked list (Addresses.hpp)");

    if (const auto address = LoaderResolve(aHash))
        return address;
    Fatal(aHash);
}
