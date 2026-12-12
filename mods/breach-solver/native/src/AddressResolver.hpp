// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// Force-included into every translation unit (CMakeLists.txt: /FI) BEFORE any
// RED4ext.SDK header, so the SDK's UniversalRelocBase::Resolve uses our
// resolver instead of its default. The default asks RED4ext for the address of
// an SDK hash and, when the hash is missing from RED4ext's address database,
// shows the "Address Resolver" dialog and terminates the game. Ours never asks
// RED4ext for a hash that is not on the build-checked list (Addresses.hpp),
// serves the SDK's CClass virtual forwarders from the game's own class vtable,
// and replaces two allocator error paths whose 2.51 hashes are unknown with
// fail-soft stubs. See Addresses.cpp and DESIGN.md.

#pragma once

#include <cstdint>
#include <type_traits>

#include <RED4ext/Detail/Memory.hpp>

namespace RED4ext::Detail
{
template<>
struct AddressResolverOverride<std::uint32_t> : std::true_type
{
    static std::uintptr_t Resolve(std::uint32_t aHash);
};
} // namespace RED4ext::Detail
