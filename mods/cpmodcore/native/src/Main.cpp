// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// CPModCore RED4ext plugin entry. Registers six script classes with static natives and
// adds their redscript declarations (shipped next to the DLL) to the script
// compilation, so the declarations exist exactly when the natives do:
//   module CPBreach:            CPBreachNative.Status/StatusText/Version/SelectCell (auto-solve, BreachInput.cpp)
//   module CPModLog:            CPLog.Write/Version (generic file log for all project mods)
//   module CPRadio:             CPRadioNative.* (Wwise position/length/seek, Radio.cpp)
//   module CPTagMarkers:        CPTagMarkerNative.* (tag marker atlas fix, TagMarkers.cpp)
//   module CPRadioStations:     CPRadioStationsNative.* (station state, queued announcements, Stations.cpp)
//   module CPRadioLive:         CPRadioLiveNative.* (station clocks, Stations.cpp and LiveClock.hpp)
// The plugin declares itself runtime-independent: it loads on every game
// version. CPLog works everywhere; SelectCell fails closed unless the exact
// supported game build is running (see BreachInput.cpp).
//
// What RED4ext treats as fatal, and how this file stays clear of it (details in
// DESIGN.md, "Implementation notes"):
//   1. An SDK address hash that RED4ext's address database lacks: the SDK shows
//      the "Address Resolver" dialog and terminates the game. Every hash goes
//      through our resolver (AddressResolver.hpp); the ones it asks RED4ext for
//      are checked at build time and again here at Load (Preflight). If one is
//      missing, Main returns false: RED4ext unloads the plugin, nothing is
//      registered, no script is added, the game runs without it.
//   2. A script validation error, e.g. a .reds declaration whose native was not
//      registered: RED4ext shows a dialog and exits. The .reds files are added
//      only after the preflight passed, and every declared native is then
//      registered unconditionally (no other failure path skips one).

#include "Addresses.hpp"
#include "BreachInput.hpp"
#include "ModLog.hpp"
#include "Radio.hpp"
#include "Stations.hpp"
#include "TagMarkers.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/IScriptable.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <Windows.h>

#include <atomic>
#include <cstdint>
#include <filesystem>
#include <map>
#include <new>
#include <string>

namespace
{
constexpr const char* kNativeClassName = "CPBreach.CPBreachNative";
constexpr const char* kLogClassName = "CPModLog.CPLog";
constexpr const char* kRadioClassName = "CPRadio.CPRadioNative";
constexpr const char* kTagMarkerClassName = "CPTagMarkers.CPTagMarkerNative";
constexpr const char* kStationsClassName = "CPRadioStations.CPRadioStationsNative";
constexpr const char* kLiveClassName = "CPRadioLive.CPRadioLiveNative";
constexpr const char* kModLogName = "CPModCore";

// An abstract native script class with static functions only. Unlike the SDK's
// TTypedClass<T> it needs no C++ instance type, so no IScriptable/ISerializable
// vtable (and none of their address hashes) ends up in the DLL. It is never
// instantiated: the construction hooks are no-ops.
struct AbstractNativeClass : RED4ext::CClass
{
    explicit AbstractNativeClass(const char* aName)
        : CClass(RED4ext::CName(aName), sizeof(RED4ext::IScriptable), {.isAbstract = true, .isNative = true})
    {
    }

    const bool IsEqual(const void* aLhs, const void* aRhs, uint32_t) final
    {
        return aLhs == aRhs;
    }

    void Assign(void*, const void*) const final
    {
    }

    void ConstructCls(void*) const final
    {
    }

    void DestructCls(void*) const final
    {
    }

    void* AllocMemory() const final
    {
        return nullptr;
    }
};

// Placement storage: the classes are built in the register callback (after the
// preflight), not by a global constructor while the DLL loads, and never destroyed.
alignas(AbstractNativeClass) unsigned char gNativeStorage[sizeof(AbstractNativeClass)];
alignas(AbstractNativeClass) unsigned char gLogStorage[sizeof(AbstractNativeClass)];
alignas(AbstractNativeClass) unsigned char gRadioStorage[sizeof(AbstractNativeClass)];
alignas(AbstractNativeClass) unsigned char gTagMarkerStorage[sizeof(AbstractNativeClass)];
alignas(AbstractNativeClass) unsigned char gStationsStorage[sizeof(AbstractNativeClass)];
alignas(AbstractNativeClass) unsigned char gLiveStorage[sizeof(AbstractNativeClass)];
AbstractNativeClass* gNativeClass = nullptr;
AbstractNativeClass* gLogClass = nullptr;
AbstractNativeClass* gRadioClass = nullptr;
AbstractNativeClass* gTagMarkerClass = nullptr;
AbstractNativeClass* gStationsClass = nullptr;
AbstractNativeClass* gLiveClass = nullptr;

RED4ext::v1::PluginHandle gHandle = nullptr;
const RED4ext::v1::Sdk* gSdk = nullptr;
bool gLoggedStatus = false;

void LogInfo(const std::string& aText)
{
    cpmc::modlog::Write(kModLogName, aText);
    if (gSdk && gSdk->logger)
        gSdk->logger->Info(gHandle, aText.c_str());
}

void LogWarn(const std::string& aText)
{
    cpmc::modlog::Write(kModLogName, "WARNING " + aText);
    if (gSdk && gSdk->logger)
        gSdk->logger->Warn(gHandle, aText.c_str());
}

void LogError(const std::string& aText)
{
    cpmc::modlog::Write(kModLogName, "ERROR " + aText);
    if (gSdk && gSdk->logger)
        gSdk->logger->Error(gHandle, aText.c_str());
}

void ResolverWarning(const char* aText)
{
    if (gSdk && gSdk->logger)
        gSdk->logger->Warn(gHandle, aText);
}

void LogStatusOnce()
{
    if (gLoggedStatus)
        return;
    gLoggedStatus = true;
    LogInfo("auto-solve backend: " + cpmc::GetStatusText());
}

// Health line: the first native that scripts actually reach says so once in
// CPModCore.log. Its absence after script use means calls are lost.
std::atomic<bool> gScriptCallSeen{false};

void NoteScriptCall(const char* aName)
{
    if (!gScriptCallSeen.exchange(true))
        LogInfo(std::string("script calls OK (first: ") + aName + ")");
}

// A handle parameter read without RED4ext::Handle: the script VM writes a
// strong reference (instance + ref count) into it. Releasing it through
// Handle's destructor could run the game's destruction path (one SDK hash of
// that path is missing in 2.51), so we only ever drop a reference that is not
// the last one. Script callers pass a variable that keeps its own reference,
// so ours is never the last; if it were, the object is leaked, not destroyed.
struct RawHandle
{
    RED4ext::IScriptable* instance = nullptr;
    RED4ext::RefCnt* refCount = nullptr;
};

// Returns false when ours was the last reference (object left alive).
bool ReleaseParam(RawHandle& aHandle) noexcept
{
    if (!aHandle.refCount)
        return true;
    auto strong = reinterpret_cast<volatile LONG*>(&aHandle.refCount->strongRefs);
    LONG current = *strong;
    bool released = false;
    while (current > 1)
    {
        const LONG previous = InterlockedCompareExchange(strong, current - 1, current);
        if (previous == current)
        {
            released = true;
            break;
        }
        current = previous;
    }
    aHandle = {};
    return released;
}

// ---- CPBreachNative ----

void Native_Status(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPBreachNative.Status");
    const auto status = cpmc::GetStatus();
    LogStatusOnce();
    if (aOut)
        *aOut = static_cast<int32_t>(status);
}

void Native_StatusText(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPBreachNative.StatusText");
    const auto text = cpmc::GetStatusText();
    LogStatusOnce();
    if (aOut)
        *aOut = RED4ext::CString(text.c_str());
}

void Native_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPBreachNative.Version");
    if (aOut)
        *aOut = RED4ext::CString(CPMC_VERSION);
}

void Native_SelectCell(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RawHandle logic;
    int32_t row = -1;
    int32_t col = -1;
    RED4ext::GetParameter(aFrame, &logic);
    RED4ext::GetParameter(aFrame, &row);
    RED4ext::GetParameter(aFrame, &col);
    aFrame->code++;
    NoteScriptCall("CPBreachNative.SelectCell");

    std::string why;
    const bool ok = cpmc::SelectCell(logic.instance, row, col, why);
    if (!ReleaseParam(logic))
        LogWarn("SelectCell: the caller passed the only reference to the controller; it is kept alive");
    if (!ok)
        LogInfo("SelectCell(" + std::to_string(row) + "," + std::to_string(col) + ") refused: " + why);
    if (aOut)
        *aOut = ok;
}

// ---- CPModLog (plain file I/O, see ModLog.cpp) ----

void Log_Write(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString mod;
    RED4ext::CString line;
    RED4ext::GetParameter(aFrame, &mod);
    RED4ext::GetParameter(aFrame, &line);
    aFrame->code++;
    const bool ok = cpmc::modlog::Write(mod.c_str(), line.c_str());
    NoteScriptCall("CPLog.Write");
    if (aOut)
        *aOut = ok;
}

void Log_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPLog.Version");
    if (aOut)
        *aOut = RED4ext::CString(CPMC_VERSION);
}

// ---- CPRadio (Wwise position, length, seek; see Radio.hpp) ----

void Radio_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioNative.Version");
    if (aOut)
        *aOut = RED4ext::CString(CPMC_VERSION);
}

void Radio_Status(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioNative.Status");
    if (aOut)
        *aOut = static_cast<int32_t>(cpmc::radio::GetStatus());
}

void Radio_StatusText(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioNative.StatusText");
    if (aOut)
        *aOut = RED4ext::CString(cpmc::radio::GetStatusText().c_str());
}

void Radio_Watch(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString eventName;
    RED4ext::GetParameter(aFrame, &eventName);
    aFrame->code++;
    NoteScriptCall("CPRadioNative.Watch");
    const bool ok = cpmc::radio::Watch(eventName.c_str());
    if (aOut)
        *aOut = ok;
}

void Radio_Position(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    RED4ext::CString eventName;
    RED4ext::GetParameter(aFrame, &eventName);
    aFrame->code++;
    NoteScriptCall("CPRadioNative.Position");
    const auto ms = cpmc::radio::Position(eventName.c_str());
    if (aOut)
        *aOut = ms;
}

void Radio_Duration(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    RED4ext::CString eventName;
    RED4ext::GetParameter(aFrame, &eventName);
    aFrame->code++;
    NoteScriptCall("CPRadioNative.Duration");
    const auto ms = cpmc::radio::Duration(eventName.c_str());
    if (aOut)
        *aOut = ms;
}

void Radio_Seek(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString eventName;
    int32_t positionMs = 0;
    RED4ext::GetParameter(aFrame, &eventName);
    RED4ext::GetParameter(aFrame, &positionMs);
    aFrame->code++;
    NoteScriptCall("CPRadioNative.Seek");
    const bool ok = cpmc::radio::Seek(eventName.c_str(), positionMs);
    if (aOut)
        *aOut = ok;
}

// ---- CPRadioStations (station state, queued announcements; see Stations.hpp) ----

void Stations_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioStationsNative.Version");
    if (aOut)
        *aOut = RED4ext::CString(CPMC_VERSION);
}

void Stations_Status(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioStationsNative.Status");
    if (aOut)
        *aOut = static_cast<int32_t>(cpmc::stations::GetStatus());
}

void Stations_StatusText(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioStationsNative.StatusText");
    if (aOut)
        *aOut = RED4ext::CString(cpmc::stations::GetStatusText().c_str());
}

// The station parameter is its audio name as a String; the game keys stations
// by the CName hash of that name.
void Stations_State(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    RED4ext::CString station;
    RED4ext::GetParameter(aFrame, &station);
    aFrame->code++;
    NoteScriptCall("CPRadioStationsNative.State");
    const auto state = cpmc::stations::State(RED4ext::CName(station.c_str()).hash);
    if (aOut)
        *aOut = state;
}

void Stations_Queued(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString station;
    RED4ext::GetParameter(aFrame, &station);
    aFrame->code++;
    NoteScriptCall("CPRadioStationsNative.Queued");
    const bool queued = cpmc::stations::Queued(RED4ext::CName(station.c_str()).hash);
    if (aOut)
        *aOut = queued;
}

void Stations_PlayQueued(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString station;
    RED4ext::GetParameter(aFrame, &station);
    aFrame->code++;
    NoteScriptCall("CPRadioStationsNative.PlayQueued");
    const bool ok = cpmc::stations::PlayQueued(RED4ext::CName(station.c_str()).hash);
    if (aOut)
        *aOut = ok;
}

// ---- CPRadioLive (station clocks, see Stations.hpp) ----

void Live_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.Version");
    if (aOut)
        *aOut = RED4ext::CString(CPMC_VERSION);
}

void Live_Status(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.Status");
    if (aOut)
        *aOut = static_cast<int32_t>(cpmc::stations::GetLiveStatus());
}

void Live_StatusText(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.StatusText");
    if (aOut)
        *aOut = RED4ext::CString(cpmc::stations::GetLiveStatusText().c_str());
}

void Live_SetLive(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    bool on = false;
    RED4ext::GetParameter(aFrame, &on);
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.SetLive");
    const bool result = cpmc::stations::SetLive(on);
    if (aOut)
        *aOut = result;
}

void Live_Clock(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    RED4ext::CString station;
    RED4ext::CString track;
    RED4ext::GetParameter(aFrame, &station);
    RED4ext::GetParameter(aFrame, &track);
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.Clock");
    const auto ms = cpmc::stations::Clock(RED4ext::CName(station.c_str()).hash, RED4ext::CName(track.c_str()).hash);
    if (aOut)
        *aOut = ms;
}

void Live_MoveTo(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString station;
    RED4ext::CString track;
    int32_t position = -1;
    RED4ext::GetParameter(aFrame, &station);
    RED4ext::GetParameter(aFrame, &track);
    RED4ext::GetParameter(aFrame, &position);
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.MoveTo");
    const bool ok =
        cpmc::stations::MoveTo(RED4ext::CName(station.c_str()).hash, RED4ext::CName(track.c_str()).hash, position);
    if (aOut)
        *aOut = ok;
}

void Live_OwnRequest(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, bool* aOut, int64_t)
{
    RED4ext::CString station;
    RED4ext::CString track;
    RED4ext::GetParameter(aFrame, &station);
    RED4ext::GetParameter(aFrame, &track);
    aFrame->code++;
    NoteScriptCall("CPRadioLiveNative.OwnRequest");
    cpmc::stations::OwnRequest(RED4ext::CName(station.c_str()).hash, RED4ext::CName(track.c_str()).hash);
    if (aOut)
        *aOut = cpmc::stations::GetLiveStatus() == cpmc::stations::Status::Ready;
}

// ---- CPTagMarkers (Stealth marker atlas, see TagMarkers.hpp) ----

void TagMarkers_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPTagMarkerNative.Version");
    if (aOut)
        *aOut = RED4ext::CString(CPMC_VERSION);
}

void TagMarkers_Status(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPTagMarkerNative.Status");
    if (aOut)
        *aOut = static_cast<int32_t>(cpmc::tagmarkers::GetStatus());
}

void TagMarkers_StatusText(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPTagMarkerNative.StatusText");
    if (aOut)
        *aOut = RED4ext::CString(cpmc::tagmarkers::GetStatusText().c_str());
}

void TagMarkers_Capacity(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    NoteScriptCall("CPTagMarkerNative.Capacity");
    if (aOut)
        *aOut = cpmc::tagmarkers::Capacity();
}

// ---- static functions ----
//
// How the game runs a native static function (verified in game 2.51, 0.2.3):
// the script VM does not call through the function object's vtable. It takes
// the function's regIndex and calls the handler stored in the global native
// handler table, which starts after the 255 opcode handlers (OpcodeHandlers
// + 255). The game's own static natives are rtti::Function objects with the
// NativeClassStaticFunction vtable, flags native+static, their class as parent
// and a regIndex into that table.
//
// RED4ext.SDK cannot build that on 2.51: CClassStaticFunction::Create needs
// hash 2920426135, which RED4ext's 2.51 address database lacks. 0.2.1/0.2.2
// used CClassFunction::Create (rtti::NativeMemberFunction) with the static
// flag instead. That object compiles and links (the class lists it under
// staticFuncs), but its constructor files the handler in the member-function
// handler table, so the regIndex the VM looks up for a static call does not
// lead to our handler: no call ever arrived.
//
// So we build static natives like the game does (and like Codeware and Mod
// Settings on 2.51): base constructor, static vtable, parent, and a handler
// slot appended to the native handler table. The three addresses are the OWN
// hashes in Addresses.hpp, preflighted at load.

constexpr std::uint32_t kOpcodeCount = 255;
// Slots after the opcodes. The 2.51 table is followed 0x40000 bytes later by
// the next known table, i.e. 32768 slots in all; stay well below that.
constexpr std::uint32_t kMaxHandlerSlot = 0x7F00;

bool gStaticRecipe = false; // all addresses for CreateStaticNative resolved

void* const* OpcodeTable()
{
    static RED4ext::UniversalRelocPtr<void*> table(RED4ext::Detail::AddressHashes::OpcodeHandlers);
    return table.GetAddr();
}

void CheckStaticRecipe(RED4ext::CRTTISystem* aRtti)
{
    using cpmc::addr::Own;
    const auto ctor = cpmc::addr::ResolveOwn(Own::RttiFunction_ctor);
    const auto vtbl = cpmc::addr::ResolveOwn(Own::NativeStaticFunction_vtbl);
    const auto count = cpmc::addr::ResolveOwn(Own::NativeHandlerCount);
    gStaticRecipe = ctor && vtbl && count && OpcodeTable();
    if (!gStaticRecipe)
    {
        LogError("static-native addresses unavailable; natives are registered but script calls will not arrive");
        return;
    }

    // Diagnostic: do the game's own static natives use that vtable and the
    // native handler table? (Sample classes with many static natives.)
    constexpr const char* kSamples[] = {"ScriptGameInstance", "inkWidgetRef", "gameObject", "IScriptable"};
    int sampled = 0;
    int onVtable = 0;
    int inTable = 0;
    const auto handlers = *reinterpret_cast<const std::uint32_t*>(count);
    for (const char* name : kSamples)
    {
        auto cls = aRtti->GetClass(RED4ext::CName(name));
        if (!cls)
            continue;
        for (auto fn : cls->staticFuncs)
        {
            if (!fn || !fn->flags.isNative)
                continue;
            ++sampled;
            if (*reinterpret_cast<const std::uintptr_t*>(fn) == vtbl)
                ++onVtable;
            if (fn->regIndex >= kOpcodeCount && fn->regIndex < kOpcodeCount + handlers)
                ++inTable;
        }
    }
    LogInfo("game static natives sampled: " + std::to_string(sampled) + ", on the static vtable: " +
            std::to_string(onVtable) + ", handler in the native table: " + std::to_string(inTable) +
            " (table holds " + std::to_string(handlers) + ")");
}

// Appends aHandler to the game's native handler table; returns its regIndex,
// or 0 when the table looks wrong.
std::uint32_t AddNativeHandler(void* aHandler)
{
    using cpmc::addr::Own;
    auto count = reinterpret_cast<std::uint32_t*>(cpmc::addr::ResolveOwn(Own::NativeHandlerCount));
    auto table = const_cast<void**>(OpcodeTable());
    if (!count || !table || *count >= kMaxHandlerSlot)
        return 0;
    const auto index = kOpcodeCount + *count;
    if (table[index] != nullptr)
        return 0; // slot taken: the count does not describe this table
    table[index] = aHandler;
    ++*count;
    return index;
}

template<typename T>
RED4ext::CClassFunction* CreateStaticNative(AbstractNativeClass& aClass, const char* aName,
                                            RED4ext::ScriptingFunction_t<T> aFn)
{
    RED4ext::CBaseFunction::Flags flags = {.isNative = true, .isStatic = true};
    if (!gStaticRecipe)
        return RED4ext::CClassFunction::Create(&aClass, aName, aName, aFn, flags); // links, never called

    using ctor_t = RED4ext::CBaseFunction* (*)(RED4ext::CBaseFunction*, RED4ext::CName, RED4ext::CName,
                                               RED4ext::CBaseFunction::Flags);
    const auto ctor = reinterpret_cast<ctor_t>(cpmc::addr::ResolveOwn(cpmc::addr::Own::RttiFunction_ctor));
    const auto vtbl = cpmc::addr::ResolveOwn(cpmc::addr::Own::NativeStaticFunction_vtbl);

    RED4ext::Memory::RTTIFunctionAllocator allocator;
    auto fn = allocator.Alloc<RED4ext::CClassStaticFunction>();
    if (!fn)
        return nullptr;
    const auto index = AddNativeHandler(reinterpret_cast<void*>(aFn));
    if (!index)
    {
        LogError(std::string("native handler table rejected ") + aName + "; it will not be callable");
        return RED4ext::CClassFunction::Create(&aClass, aName, aName, aFn, flags);
    }
    ctor(fn, RED4ext::CNamePool::Add(aName), RED4ext::CNamePool::Add(aName), flags);
    *reinterpret_cast<std::uintptr_t*>(fn) = vtbl;
    fn->flags = flags;
    fn->parent = &aClass;
    fn->regIndex = index;
    return fn;
}

template<typename T>
RED4ext::CClassFunction* AddStatic(AbstractNativeClass& aClass, const char* aName, RED4ext::ScriptingFunction_t<T> aFn,
                                   const char* aReturnType)
{
    auto fn = CreateStaticNative(aClass, aName, aFn);
    if (!fn)
    {
        LogError(std::string("could not create native ") + aName);
        return nullptr;
    }
    if (aReturnType && !fn->SetReturnType(aReturnType))
        LogWarn(std::string("return type of ") + aName + " not set");
    return fn;
}

// CClass::RegisterFunction files static-flagged functions under staticFuncs.
void Register(AbstractNativeClass& aClass, RED4ext::CClassFunction* aFn)
{
    if (aFn)
        aClass.RegisterFunction(aFn);
}

void AddParam(RED4ext::CClassFunction* aFn, const char* aType, const char* aName)
{
    if (aFn && !aFn->AddParam(aType, aName))
        LogWarn(std::string("parameter ") + aName + " (" + aType + ") not added");
}

// ---- registration ----

void RegisterTypes()
{
    auto rtti = RED4ext::CRTTISystem::Get();
    if (auto scriptable = rtti->GetClass("IScriptable"))
        cpmc::addr::SetClassVtableSource(scriptable);

    RED4ext::CNamePool::Add(kNativeClassName);
    RED4ext::CNamePool::Add(kLogClassName);
    RED4ext::CNamePool::Add(kRadioClassName);
    RED4ext::CNamePool::Add(kTagMarkerClassName);
    RED4ext::CNamePool::Add(kStationsClassName);
    RED4ext::CNamePool::Add(kLiveClassName);
    gNativeClass = new (gNativeStorage) AbstractNativeClass(kNativeClassName);
    gLogClass = new (gLogStorage) AbstractNativeClass(kLogClassName);
    gRadioClass = new (gRadioStorage) AbstractNativeClass(kRadioClassName);
    gTagMarkerClass = new (gTagMarkerStorage) AbstractNativeClass(kTagMarkerClassName);
    gStationsClass = new (gStationsStorage) AbstractNativeClass(kStationsClassName);
    gLiveClass = new (gLiveStorage) AbstractNativeClass(kLiveClassName);
    rtti->RegisterType(gNativeClass);
    rtti->RegisterType(gLogClass);
    rtti->RegisterType(gRadioClass);
    rtti->RegisterType(gTagMarkerClass);
    rtti->RegisterType(gStationsClass);
    rtti->RegisterType(gLiveClass);
}

void PostRegisterTypes()
{
    if (!gNativeClass || !gLogClass || !gRadioClass || !gTagMarkerClass || !gStationsClass || !gLiveClass)
        return;
    auto rtti = RED4ext::CRTTISystem::Get();
    auto scriptable = rtti->GetClass("IScriptable");
    cpmc::addr::SetClassVtableSource(scriptable);
    gNativeClass->parent = scriptable;
    gLogClass->parent = scriptable;
    gRadioClass->parent = scriptable;
    gTagMarkerClass->parent = scriptable;
    gStationsClass->parent = scriptable;
    gLiveClass->parent = scriptable;
    LogInfo(cpmc::addr::SelfTest());

    CheckStaticRecipe(rtti);

    auto& native = *gNativeClass;
    Register(native, AddStatic(native, "Status", &Native_Status, "Int32"));
    Register(native, AddStatic(native, "StatusText", &Native_StatusText, "String"));
    Register(native, AddStatic(native, "Version", &Native_Version, "String"));
    {
        auto fn = AddStatic(native, "SelectCell", &Native_SelectCell, "Bool");
        AddParam(fn, "handle:inkWidgetLogicController", "logic");
        AddParam(fn, "Int32", "row");
        AddParam(fn, "Int32", "col");
        Register(native, fn);
    }

    auto& log = *gLogClass;
    {
        auto fn = AddStatic(log, "Write", &Log_Write, "Bool");
        AddParam(fn, "String", "mod");
        AddParam(fn, "String", "line");
        Register(log, fn);
    }
    Register(log, AddStatic(log, "Version", &Log_Version, "String"));

    // CPRadio: always registered (its .reds declares them); without the Wwise
    // addresses or the hook they report "unavailable" (Status != 0).
    auto& radio = *gRadioClass;
    Register(radio, AddStatic(radio, "Version", &Radio_Version, "String"));
    Register(radio, AddStatic(radio, "Status", &Radio_Status, "Int32"));
    Register(radio, AddStatic(radio, "StatusText", &Radio_StatusText, "String"));
    {
        auto fn = AddStatic(radio, "Watch", &Radio_Watch, "Bool");
        AddParam(fn, "String", "eventName");
        Register(radio, fn);
    }
    {
        auto fn = AddStatic(radio, "Position", &Radio_Position, "Int32");
        AddParam(fn, "String", "eventName");
        Register(radio, fn);
    }
    {
        auto fn = AddStatic(radio, "Duration", &Radio_Duration, "Int32");
        AddParam(fn, "String", "eventName");
        Register(radio, fn);
    }
    {
        auto fn = AddStatic(radio, "Seek", &Radio_Seek, "Bool");
        AddParam(fn, "String", "eventName");
        AddParam(fn, "Int32", "positionMs");
        Register(radio, fn);
    }
    // CPTagMarkers: always registered; Capacity() is 0 unless the atlas fix is active.
    auto& markers = *gTagMarkerClass;
    Register(markers, AddStatic(markers, "Version", &TagMarkers_Version, "String"));
    Register(markers, AddStatic(markers, "Status", &TagMarkers_Status, "Int32"));
    Register(markers, AddStatic(markers, "StatusText", &TagMarkers_StatusText, "String"));
    Register(markers, AddStatic(markers, "Capacity", &TagMarkers_Capacity, "Int32"));
    // CPRadioStations: always registered; State() is -1 and the rest false unless Status() is 0.
    auto& stations = *gStationsClass;
    Register(stations, AddStatic(stations, "Version", &Stations_Version, "String"));
    Register(stations, AddStatic(stations, "Status", &Stations_Status, "Int32"));
    Register(stations, AddStatic(stations, "StatusText", &Stations_StatusText, "String"));
    {
        auto fn = AddStatic(stations, "State", &Stations_State, "Int32");
        AddParam(fn, "String", "station");
        Register(stations, fn);
    }
    {
        auto fn = AddStatic(stations, "Queued", &Stations_Queued, "Bool");
        AddParam(fn, "String", "station");
        Register(stations, fn);
    }
    {
        auto fn = AddStatic(stations, "PlayQueued", &Stations_PlayQueued, "Bool");
        AddParam(fn, "String", "station");
        Register(stations, fn);
    }
    // CPRadioLive: always registered; Clock() is -1 and the rest false unless Status() is 0.
    auto& live = *gLiveClass;
    Register(live, AddStatic(live, "Version", &Live_Version, "String"));
    Register(live, AddStatic(live, "Status", &Live_Status, "Int32"));
    Register(live, AddStatic(live, "StatusText", &Live_StatusText, "String"));
    {
        auto fn = AddStatic(live, "SetLive", &Live_SetLive, "Bool");
        AddParam(fn, "Bool", "on");
        Register(live, fn);
    }
    {
        auto fn = AddStatic(live, "Clock", &Live_Clock, "Int32");
        AddParam(fn, "String", "station");
        AddParam(fn, "String", "track");
        Register(live, fn);
    }
    {
        auto fn = AddStatic(live, "MoveTo", &Live_MoveTo, "Bool");
        AddParam(fn, "String", "station");
        AddParam(fn, "String", "track");
        AddParam(fn, "Int32", "positionMs");
        Register(live, fn);
    }
    {
        auto fn = AddStatic(live, "OwnRequest", &Live_OwnRequest, "Bool");
        AddParam(fn, "String", "station");
        AddParam(fn, "String", "track");
        Register(live, fn);
    }
    LogInfo("registered statics: CPBreach.CPBreachNative " + std::to_string(native.staticFuncs.Size()) +
            ", CPModLog.CPLog " + std::to_string(log.staticFuncs.Size()) + ", CPRadio.CPRadioNative " +
            std::to_string(radio.staticFuncs.Size()) + ", CPTagMarkers.CPTagMarkerNative " +
            std::to_string(markers.staticFuncs.Size()) + ", CPRadioStations.CPRadioStationsNative " +
            std::to_string(stations.staticFuncs.Size()) + "; CPRadio " + cpmc::radio::GetStatusText());
}

std::filesystem::path PluginFolder()
{
    HMODULE self = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                            reinterpret_cast<LPCWSTR>(&PluginFolder), &self))
        return {};
    wchar_t path[MAX_PATH * 2] = {};
    const DWORD len = GetModuleFileNameW(self, path, static_cast<DWORD>(std::size(path)));
    if (len == 0 || len >= std::size(path))
        return {};
    return std::filesystem::path(std::wstring(path, len)).parent_path();
}

void AddScript(const std::filesystem::path& aFolder, const wchar_t* aFile)
{
    std::error_code ec;
    const auto file = aFolder / aFile;
    if (!std::filesystem::exists(file, ec))
    {
        LogWarn("script declaration file missing next to the DLL");
        return;
    }
    if (gSdk && gSdk->scripts && !gSdk->scripts->Add(gHandle, file.c_str()))
        LogWarn("could not add a script declaration file");
}
} // namespace

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle aHandle, RED4ext::v1::EMainReason aReason,
                                        const RED4ext::v1::Sdk* aSdk)
{
    switch (aReason)
    {
    case RED4ext::v1::EMainReason::Load:
    {
        gHandle = aHandle;
        gSdk = aSdk;
        cpmc::addr::SetLogSink(&ResolverWarning);

        // Nothing below may touch a game address before this check passed.
        std::string problems;
        if (!cpmc::addr::Preflight(problems))
        {
            LogError(std::string("CPModCore ") + CPMC_VERSION +
                     " disabled itself (natives and scripts not registered): RED4ext's address database lacks " +
                     problems + ". Update RED4ext / this plugin for the current game version.");
            return false; // RED4ext unloads the plugin; the game runs without it
        }

        auto rtti = RED4ext::CRTTISystem::Get();
        rtti->AddRegisterCallback(RegisterTypes);
        rtti->AddPostRegisterCallback(PostRegisterTypes);
        const auto folder = PluginFolder();
        AddScript(folder, L"CPBreach.reds");
        AddScript(folder, L"CPModLog.reds");
        AddScript(folder, L"CPRadio.reds");
        AddScript(folder, L"CPTagMarkers.reds");
        AddScript(folder, L"CPRadioStations.reds");
        AddScript(folder, L"CPRadioLive.reds");
        // Optional: a missing Wwise address or a failed hook only turns CPRadio off.
        cpmc::radio::Install(aHandle, aSdk);
        // Optional (exact game build only): radio station state and queued announcements.
        cpmc::stations::Install(aHandle, aSdk);
        LogInfo("radio stations: " + cpmc::stations::GetStatusText());
        // Optional: must run before the HUD creates the marker pool (it does at load).
        cpmc::tagmarkers::Install();
        LogInfo("tag markers: " + cpmc::tagmarkers::GetStatusText());
        LogInfo(std::string("CPModCore ") + CPMC_VERSION + " loaded (address preflight passed)");
        break;
    }
    case RED4ext::v1::EMainReason::Unload:
        cpmc::stations::Uninstall(gHandle, gSdk);
        cpmc::radio::Uninstall(gHandle, gSdk);
        cpmc::tagmarkers::Uninstall();
        if (const auto hits = cpmc::addr::StubHits())
            LogWarn("fail-soft address stubs ran " + std::to_string(hits) + " time(s)");
        break;
    }
    return true;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* aInfo)
{
    aInfo->name = L"CPModCore";
    aInfo->author = L"cp2077-modding";
    aInfo->version = RED4EXT_V1_SEMVER(CPMC_VERSION_MAJOR, CPMC_VERSION_MINOR, CPMC_VERSION_PATCH);
    aInfo->runtime = RED4EXT_V1_RUNTIME_VERSION_INDEPENDENT;
    aInfo->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
}

RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}
