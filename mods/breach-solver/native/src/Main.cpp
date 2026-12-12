// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// RED4ext plugin entry. Registers two script classes with static natives and
// adds their redscript declarations (shipped next to the DLL) to the script
// compilation, so the declarations exist exactly when the DLL is loaded:
//   module BreachSolver.Native: BreachSolverNative.Status/StatusText/Version/SelectCell
//   module CPModLog:            CPLog.Write/Version (generic file log for all project mods)
// The plugin declares itself runtime-independent: it loads on every game
// version. CPLog works everywhere; SelectCell fails closed unless the exact
// supported game build is running (see BreachInput.cpp).

#include "BreachInput.hpp"
#include "ModLog.hpp"

#include <RED4ext/RED4ext.hpp>
#include <RED4ext/RTTITypes.hpp>
#include <RED4ext/Scripting/IScriptable.hpp>
#include <RED4ext/Scripting/Utils.hpp>

#include <Windows.h>

#include <filesystem>
#include <string>

namespace
{
struct BreachSolverNativeObj : RED4ext::IScriptable
{
    RED4ext::CClass* GetNativeType() override;
};

struct CPLogObj : RED4ext::IScriptable
{
    RED4ext::CClass* GetNativeType() override;
};

constexpr const char* kNativeClassName = "BreachSolver.Native.BreachSolverNative";
constexpr const char* kLogClassName = "CPModLog.CPLog";

RED4ext::TTypedClass<BreachSolverNativeObj> gNativeClass(kNativeClassName, {.isAbstract = true, .isNative = true});
RED4ext::TTypedClass<CPLogObj> gLogClass(kLogClassName, {.isAbstract = true, .isNative = true});

RED4ext::v1::PluginHandle gHandle = nullptr;
const RED4ext::v1::Sdk* gSdk = nullptr;
bool gLoggedStatus = false;

void LogInfo(const std::string& aText)
{
    if (gSdk && gSdk->logger)
        gSdk->logger->Info(gHandle, aText.c_str());
}

void LogStatusOnce()
{
    if (gLoggedStatus)
        return;
    gLoggedStatus = true;
    LogInfo("auto-solve backend: " + bsn::GetStatusText());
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
    RED4ext::Handle<RED4ext::IScriptable> logic;
    int32_t row = -1;
    int32_t col = -1;
    RED4ext::GetParameter(aFrame, &logic);
    RED4ext::GetParameter(aFrame, &row);
    RED4ext::GetParameter(aFrame, &col);
    aFrame->code++;

    std::string why;
    const bool ok = bsn::SelectCell(logic.instance, row, col, why);
    if (!ok)
        LogInfo("SelectCell(" + std::to_string(row) + "," + std::to_string(col) + ") refused: " + why);
    if (aOut)
        *aOut = ok;
}

// ---- CPModLog ----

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

// ---- registration ----

template<typename T>
RED4ext::CClassStaticFunction* AddStatic(RED4ext::CClass& aClass, const char* aName, RED4ext::ScriptingFunction_t<T> aFn,
                                         const char* aReturnType)
{
    RED4ext::CBaseFunction::Flags flags = {.isNative = true, .isStatic = true};
    auto fn = RED4ext::CClassStaticFunction::Create(&aClass, aName, aName, aFn, flags);
    fn->flags = flags;
    if (aReturnType)
        fn->SetReturnType(aReturnType);
    return fn;
}

void RegisterTypes()
{
    RED4ext::CNamePool::Add(kNativeClassName);
    RED4ext::CNamePool::Add(kLogClassName);
    auto rtti = RED4ext::CRTTISystem::Get();
    rtti->RegisterType(&gNativeClass);
    rtti->RegisterType(&gLogClass);
}

void PostRegisterTypes()
{
    auto rtti = RED4ext::CRTTISystem::Get();
    auto scriptable = rtti->GetClass("IScriptable");
    gNativeClass.parent = scriptable;
    gLogClass.parent = scriptable;

    gNativeClass.RegisterFunction(AddStatic(gNativeClass, "Status", &Native_Status, "Int32"));
    gNativeClass.RegisterFunction(AddStatic(gNativeClass, "StatusText", &Native_StatusText, "String"));
    gNativeClass.RegisterFunction(AddStatic(gNativeClass, "Version", &Native_Version, "String"));
    {
        auto fn = AddStatic(gNativeClass, "SelectCell", &Native_SelectCell, "Bool");
        fn->AddParam("handle:inkWidgetLogicController", "logic");
        fn->AddParam("Int32", "row");
        fn->AddParam("Int32", "col");
        gNativeClass.RegisterFunction(fn);
    }
    {
        auto fn = AddStatic(gLogClass, "Write", &Log_Write, "Bool");
        fn->AddParam("String", "mod");
        fn->AddParam("String", "line");
        gLogClass.RegisterFunction(fn);
    }
    gLogClass.RegisterFunction(AddStatic(gLogClass, "Version", &Log_Version, "String"));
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
        if (gSdk && gSdk->logger)
            gSdk->logger->Warn(gHandle, "script declaration file missing next to the DLL");
        return;
    }
    if (gSdk && gSdk->scripts && !gSdk->scripts->Add(gHandle, file.c_str()) && gSdk->logger)
        gSdk->logger->Warn(gHandle, "could not add a script declaration file");
}
} // namespace

RED4ext::CClass* BreachSolverNativeObj::GetNativeType()
{
    return &gNativeClass;
}

RED4ext::CClass* CPLogObj::GetNativeType()
{
    return &gLogClass;
}

RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle aHandle, RED4ext::v1::EMainReason aReason,
                                        const RED4ext::v1::Sdk* aSdk)
{
    switch (aReason)
    {
    case RED4ext::v1::EMainReason::Load:
    {
        gHandle = aHandle;
        gSdk = aSdk;
        auto rtti = RED4ext::CRTTISystem::Get();
        rtti->AddRegisterCallback(RegisterTypes);
        rtti->AddPostRegisterCallback(PostRegisterTypes);
        const auto folder = PluginFolder();
        AddScript(folder, L"BreachSolverNative.reds");
        AddScript(folder, L"CPModLog.reds");
        LogInfo(std::string("BreachSolverNative ") + BSN_VERSION + " loaded");
        break;
    }
    case RED4ext::v1::EMainReason::Unload:
        break;
    }
    return true;
}

RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* aInfo)
{
    aInfo->name = L"BreachSolverNative";
    aInfo->author = L"cp2077-modding";
    aInfo->version = RED4EXT_V1_SEMVER(0, 2, 0);
    aInfo->runtime = RED4EXT_V1_RUNTIME_VERSION_INDEPENDENT;
    aInfo->sdk = RED4EXT_V1_SDK_VERSION_CURRENT;
}

RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports()
{
    return RED4EXT_API_VERSION_1;
}
