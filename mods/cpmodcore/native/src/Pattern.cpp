// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla

#include "Pattern.hpp"

#include <Windows.h>

#include <cstring>
#include <vector>

namespace cpmc
{
Section GetGameTextSection() noexcept
{
    return GetTextSection(GetModuleHandleW(nullptr));
}

Section GetTextSection(const void* aImageBase) noexcept
{
    Section result;
    auto base = static_cast<const std::uint8_t*>(aImageBase);
    if (!base)
    {
        return result;
    }
    auto dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE)
    {
        return result;
    }
    auto nt = reinterpret_cast<const IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
    if (nt->Signature != IMAGE_NT_SIGNATURE)
    {
        return result;
    }
    auto section = IMAGE_FIRST_SECTION(nt);
    for (WORD i = 0; i < nt->FileHeader.NumberOfSections; ++i, ++section)
    {
        if (std::memcmp(section->Name, ".text", 6) == 0)
        {
            result.begin = base + section->VirtualAddress;
            result.size = section->Misc.VirtualSize;
            break;
        }
    }
    return result;
}

namespace
{
int HexValue(char aChar) noexcept
{
    if (aChar >= '0' && aChar <= '9')
        return aChar - '0';
    if (aChar >= 'A' && aChar <= 'F')
        return aChar - 'A' + 10;
    if (aChar >= 'a' && aChar <= 'f')
        return aChar - 'a' + 10;
    return -1;
}

// Parses the pattern into bytes and a mask (true = must match). Returns false on a syntax error.
bool Parse(std::string_view aPattern, std::vector<std::uint8_t>& aBytes, std::vector<bool>& aMask) noexcept
{
    try
    {
        std::size_t i = 0;
        while (i < aPattern.size())
        {
            if (aPattern[i] == ' ')
            {
                ++i;
                continue;
            }
            if (i + 1 >= aPattern.size())
                return false;
            if (aPattern[i] == '?' && aPattern[i + 1] == '?')
            {
                aBytes.push_back(0);
                aMask.push_back(false);
            }
            else
            {
                const int hi = HexValue(aPattern[i]);
                const int lo = HexValue(aPattern[i + 1]);
                if (hi < 0 || lo < 0)
                    return false;
                aBytes.push_back(static_cast<std::uint8_t>(hi * 16 + lo));
                aMask.push_back(true);
            }
            i += 2;
        }
        return !aBytes.empty() && aMask.front();
    }
    catch (...)
    {
        return false;
    }
}
} // namespace

std::vector<std::uintptr_t> FindPattern(const Section& aSection, std::string_view aPattern,
                                        std::size_t aMaxHits) noexcept
{
    std::vector<std::uintptr_t> hits;
    try
    {
        std::vector<std::uint8_t> bytes;
        std::vector<bool> mask;
        if (!aSection.begin || !Parse(aPattern, bytes, mask) || aSection.size < bytes.size())
        {
            return hits;
        }
        const std::uint8_t first = bytes.front();
        const std::size_t last = aSection.size - bytes.size();
        for (std::size_t pos = 0; pos <= last; ++pos)
        {
            const std::uint8_t* p = aSection.begin + pos;
            if (*p != first)
                continue;
            bool ok = true;
            for (std::size_t k = 1; k < bytes.size(); ++k)
            {
                if (mask[k] && p[k] != bytes[k])
                {
                    ok = false;
                    break;
                }
            }
            if (ok)
            {
                hits.push_back(reinterpret_cast<std::uintptr_t>(p));
                if (hits.size() >= aMaxHits)
                    break;
            }
        }
    }
    catch (...)
    {
        hits.clear();
    }
    return hits;
}
bool ReadGameFileVersion(std::uint16_t (&aOut)[4]) noexcept
{
    try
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
    catch (...)
    {
        return false;
    }
}

std::string VersionString(const std::uint16_t (&aVer)[4])
{
    return std::to_string(aVer[0]) + "." + std::to_string(aVer[1]) + "." + std::to_string(aVer[2]) + "." +
           std::to_string(aVer[3]);
}
} // namespace cpmc
