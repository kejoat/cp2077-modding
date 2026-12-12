// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// RED4ext plugin entry. Registers two script classes with static natives and
// adds their redscript declarations (shipped next to the DLL) to the script
// compilation, so the declarations exist exactly when the natives do:
//   module BreachSolver.Native: BreachSolverNative.Status/StatusText/Version/SelectCell
//   module CPModLog:            CPLog.Write/Version (generic file log for all project mods)
// The plugin declares itself runtime-independent: it loads on every game
// version. CPLog works everywhere; SelectCell fails closed unless the exact
// supported game build is running (see BreachInput.cpp).
//
// What RED4ext treats as fatal, and how this file stays clear of it (details in
// DESIGN.md, "Implementation notes v0.2.1"):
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

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/IScriptable.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <Windows.h>

#include <filesystem>
#include <map>
#include <new>
#include <string>

namespace
{
constexpr const char* kNativeClassName = "BreachSolver.Native.BreachSolverNative";
constexpr const char* kLogClassName = "CPModLog.CPLog";
constexpr const char* kModLogName = "BreachSolverNative";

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
AbstractNativeClass* gNativeClass = nullptr;
AbstractNativeClass* gLogClass = nullptr;

RED4ext::v1::PluginHandle gHandle = nullptr;
const RED4ext::v1::Sdk* gSdk = nullptr;
bool gLoggedStatus = false;

void LogInfo(const std::string& aText)
{
    bsn::modlog::Write(kModLogName, aText);
    if (gSdk && gSdk->logger)
        gSdk->logger->Info(gHandle, aText.c_str());
}

void LogWarn(const std::string& aText)
{
    bsn::modlog::Write(kModLogName, "WARNING " + aText);
    if (gSdk && gSdk->logger)
        gSdk->logger->Warn(gHandle, aText.c_str());
}

void LogError(const std::string& aText)
{
    bsn::modlog::Write(kModLogName, "ERROR " + aText);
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
    LogInfo("auto-solve backend: " + bsn::GetStatusText());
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

// ---- BreachSolverNative ----

void Native_Status(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, int32_t* aOut, int64_t)
{
    aFrame->code++;
    const auto status = bsn::GetStatus();
    LogStatusOnce();
    if (aOut)
        *aOut = static_cast<int32_t>(status);
}

void Native_StatusText(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    const auto text = bsn::GetStatusText();
    LogStatusOnce();
    if (aOut)
        *aOut = RED4ext::CString(text.c_str());
}

void Native_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    if (aOut)
        *aOut = RED4ext::CString(BSN_VERSION);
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

    std::string why;
    const bool ok = bsn::SelectCell(logic.instance, row, col, why);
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
    const bool ok = bsn::modlog::Write(mod.c_str(), line.c_str());
    if (aOut)
        *aOut = ok;
}

void Log_Version(RED4ext::IScriptable*, RED4ext::CStackFrame* aFrame, RED4ext::CString* aOut, int64_t)
{
    aFrame->code++;
    if (aOut)
        *aOut = RED4ext::CString(BSN_VERSION);
}

// ---- static functions ----
//
// RED4ext.SDK's CClassStaticFunction::Create calls the game's static-function
// constructor by hash 2920426135, which 2.51's address database does not have:
// 2.51 has no separate static-function class any more. Its native static
// functions are rtti::NativeMemberFunction objects (CClassFunction in the SDK,
// constructor hash present) with flags.isStatic set. So we create those, and
// as a guard against a future layout change we look at the game's own native
// static functions: if they use a different vtable with the same field layout,
// ours get that vtable too.

const void* gStaticVtable = nullptr; // vtable the game's native static functions use (nullptr: as created)

const void* VtableOf(const void* aObject)
{
    return *static_cast<const void* const*>(aObject);
}

void DetectStaticFunctionVtable(RED4ext::CRTTISystem* aRtti)
{
    // Classes with many native static functions in every game version since 1.x.
    constexpr const char* kSamples[] = {"ScriptGameInstance", "inkWidgetRef", "gameObject", "IScriptable"};
    std::map<const void*, int> statics;
    std::map<const void*, int> members;
    const RED4ext::CClassFunction* sample = nullptr;
    for (const char* name : kSamples)
    {
        auto cls = aRtti->GetClass(RED4ext::CName(name));
        if (!cls)
            continue;
        for (auto fn : cls->staticFuncs)
        {
            const auto vtbl = reinterpret_cast<std::uintptr_t>(fn ? VtableOf(fn) : nullptr);
            if (fn && fn->flags.isNative && fn->flags.isStatic && bsn::addr::InGameImage(vtbl))
            {
                ++statics[VtableOf(fn)];
                if (!sample)
                    sample = fn;
            }
        }
        for (auto fn : cls->funcs)
            if (fn && fn->flags.isNative && !fn->flags.isStatic)
                ++members[VtableOf(fn)];
    }
    const void* bestStatic = nullptr;
    int bestCount = 0;
    for (const auto& [vtbl, count] : statics)
        if (count > bestCount)
            bestStatic = vtbl, bestCount = count;
    const void* bestMember = nullptr;
    int bestMemberCount = 0;
    for (const auto& [vtbl, count] : members)
        if (count > bestMemberCount)
            bestMember = vtbl, bestMemberCount = count;

    if (!bestStatic)
    {
        LogWarn("no native static function found in the sample classes; using the member-function vtable");
        return;
    }
    if (bestStatic == bestMember)
    {
        LogInfo("native static functions use the member-function vtable (" + std::to_string(bestCount) +
                " sampled), as expected for 2.5x");
        return;
    }
    // Same field layout as CClassFunction? (parent at 0xF0, registration index at 0xF8)
    auto fn = const_cast<RED4ext::CClassFunction*>(sample);
    if (fn->GetParent() == fn->parent && fn->GetRegIndex() == fn->regIndex)
    {
        gStaticVtable = bestStatic;
        LogInfo("native static functions use their own vtable with the member layout; using it");
    }
    else
    {
        LogWarn("native static functions use a different layout; using the member-function vtable");
    }
}

template<typename T>
RED4ext::CClassFunction* AddStatic(AbstractNativeClass& aClass, const char* aName, RED4ext::ScriptingFunction_t<T> aFn,
                                   const char* aReturnType)
{
    RED4ext::CBaseFunction::Flags flags = {.isNative = true, .isStatic = true};
    auto fn = RED4ext::CClassFunction::Create(&aClass, aName, aName, aFn, flags);
    if (!fn)
    {
        LogError(std::string("could not create native ") + aName);
        return nullptr;
    }
    fn->flags = flags;
    if (gStaticVtable)
        *reinterpret_cast<const void**>(fn) = gStaticVtable;
    if (aReturnType && !fn->SetReturnType(aReturnType))
        LogWarn(std::string("return type of ") + aName + " not set");
    return fn;
}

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
        bsn::addr::SetClassVtableSource(scriptable);

    RED4ext::CNamePool::Add(kNativeClassName);
    RED4ext::CNamePool::Add(kLogClassName);
    gNativeClass = new (gNativeStorage) AbstractNativeClass(kNativeClassName);
    gLogClass = new (gLogStorage) AbstractNativeClass(kLogClassName);
    rtti->RegisterType(gNativeClass);
    rtti->RegisterType(gLogClass);
}

void PostRegisterTypes()
{
    if (!gNativeClass || !gLogClass)
        return;
    auto rtti = RED4ext::CRTTISystem::Get();
    auto scriptable = rtti->GetClass("IScriptable");
    bsn::addr::SetClassVtableSource(scriptable);
    gNativeClass->parent = scriptable;
    gLogClass->parent = scriptable;
    LogInfo(bsn::addr::SelfTest());

    DetectStaticFunctionVtable(rtti);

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
        bsn::addr::SetLogSink(&ResolverWarning);

        // Nothing below may touch a game address before this check passed.
        std::string problems;
        if (!bsn::addr::Preflight(problems))
        {
            LogError(std::string("BreachSolverNative ") + BSN_VERSION +
                     " disabled itself (natives and scripts not registered): RED4ext's address database lacks " +
                     problems + ". Update RED4ext / this plugin for the current game version.");
            return false; // RED4ext unloads the plugin; the game runs without it
        }

        auto rtti = RED4ext::CRTTISystem::Get();
        rtti->AddRegisterCallback(RegisterTypes);
        rtti->AddPostRegisterCallback(PostRegisterTypes);
        const auto folder = PluginFolder();
        AddScript(folder, L"BreachSolverNative.reds");
        AddScript(folder, L"CPModLog.reds");
        LogInfo(std::string("BreachSolverNative ") + BSN_VERSION + " loaded (address preflight passed)");
        break;
    }
    case RED4ext::v1::EMainReason::Unload:
        if (const auto hits = bsn::addr::StubHits())
            LogWarn("fail-soft address stubs ran " + std::to_string(hits) + " time(s)");
        break;
    }
    return true;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* aInfo)
{
    aInfo->name = L"BreachSolverNative";
    aInfo->author = L"cp2077-modding";
    aInfo->version = RED4EXT_V1_SEMVER(0, 2, 1);
    aInfo->runtime = RED4EXT_V1_RUNTIME_VERSION_INDEPENDENT;
    aInfo->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
}

RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}
