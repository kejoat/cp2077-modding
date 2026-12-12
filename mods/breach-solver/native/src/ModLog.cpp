// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

#include "ModLog.hpp"

#include <Windows.h>

#include <cstdio>
#include <filesystem>
#include <mutex>
#include <string>

namespace bsn::modlog
{
namespace
{
constexpr ULONGLONG kRotateBytes = 1024ull * 1024ull;

std::mutex gMutex;

// <game>\red4ext\logs\cp2077-modding (the exe is <game>\bin\x64\Cyberpunk2077.exe).
bool LogFolder(std::wstring& aOut)
{
    wchar_t path[MAX_PATH * 2] = {};
    const DWORD len = GetModuleFileNameW(nullptr, path, static_cast<DWORD>(std::size(path)));
    if (len == 0 || len >= std::size(path))
        return false;
    std::wstring dir(path, len);
    for (int up = 0; up < 3; ++up) // file name, x64, bin
    {
        const auto slash = dir.find_last_of(L"\\/");
        if (slash == std::wstring::npos)
            return false;
        dir.resize(slash);
    }
    aOut = dir + L"\\red4ext\\logs\\cp2077-modding";
    return true;
}

bool EnsureFolder(const std::wstring& aFolder)
{
    std::error_code ec;
    std::filesystem::create_directories(aFolder, ec);
    return std::filesystem::is_directory(aFolder, ec);
}

std::string Timestamp()
{
    SYSTEMTIME t{};
    GetLocalTime(&t);
    char buf[32] = {};
    std::snprintf(buf, sizeof(buf), "%04u-%02u-%02u %02u:%02u:%02u.%03u", t.wYear, t.wMonth, t.wDay, t.wHour,
                  t.wMinute, t.wSecond, t.wMilliseconds);
    return buf;
}

void RotateIfLarge(const std::wstring& aFile, const std::wstring& aOld)
{
    WIN32_FILE_ATTRIBUTE_DATA data{};
    if (!GetFileAttributesExW(aFile.c_str(), GetFileExInfoStandard, &data))
        return;
    const ULONGLONG size = (static_cast<ULONGLONG>(data.nFileSizeHigh) << 32) | data.nFileSizeLow;
    if (size > kRotateBytes)
        MoveFileExW(aFile.c_str(), aOld.c_str(), MOVEFILE_REPLACE_EXISTING);
}
} // namespace

bool IsValidModName(std::string_view aMod) noexcept
{
    if (aMod.empty() || aMod.size() > 64 || aMod.front() == '.')
        return false;
    for (const char c : aMod)
    {
        const bool ok = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' ||
                        c == '-' || c == '.';
        if (!ok)
            return false;
    }
    return aMod.find("..") == std::string_view::npos;
}

bool Write(std::string_view aMod, std::string_view aLine) noexcept
{
    try
    {
        if (!IsValidModName(aMod))
            return false;

        std::string text = Timestamp();
        text.push_back(' ');
        text.reserve(text.size() + aLine.size() + 1);
        for (const char c : aLine)
            text.push_back(c == '\r' || c == '\n' ? ' ' : c); // one entry per line
        text.push_back('\n');

        std::lock_guard lock(gMutex);
        std::wstring folder;
        if (!LogFolder(folder) || !EnsureFolder(folder))
            return false;
        const std::wstring mod(aMod.begin(), aMod.end()); // ASCII only (checked above)
        const std::wstring file = folder + L"\\" + mod + L".log";
        RotateIfLarge(file, folder + L"\\" + mod + L".old.log");

        HANDLE h = CreateFileW(file.c_str(), FILE_APPEND_DATA, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                               nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (h == INVALID_HANDLE_VALUE)
            return false;
        DWORD written = 0;
        // Unbuffered WriteFile: the line is in the OS cache when this returns, so it survives a game crash.
        // (No FlushFileBuffers: a disk sync per line would stall the game thread.)
        const BOOL ok = WriteFile(h, text.data(), static_cast<DWORD>(text.size()), &written, nullptr);
        CloseHandle(h);
        return ok && written == text.size();
    }
    catch (...)
    {
        return false;
    }
}
} // namespace bsn::modlog
