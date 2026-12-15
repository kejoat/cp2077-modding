# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
#
# BreachSolverNative: RED4ext plugin for breach-solver (auto-solve backend) plus
# the generic CPModLog file logger, the CPRadio natives (Wwise playback
# position and seek, used by choombox) and the CPTagMarkers atlas fix (tag
# marker pool, used by better-hacking) and the CPRadioStations natives (station
# state and queued announcements, used by choombox). Build with native/build.ps1 (MSVC, x64).
# RED4ext.SDK (MIT) is fetched at configure time; pass
# -DFETCHCONTENT_SOURCE_DIR_RED4EXT_SDK=<checkout> to use a local checkout.

cmake_minimum_required(VERSION 3.21)

project(BreachSolverNative VERSION 0.2.7 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
  message(FATAL_ERROR "BreachSolverNative must be built for x64.")
endif()

include(FetchContent)

# Pinned to a known commit of github.com/WopsS/RED4ext.SDK (master, 2026-12-09),
# downloaded as the GitHub source archive and checked against its SHA-256.
set(RED4EXT_SDK_COMMIT "73092eaace95f65a5859eaadef1da5bc4682f23e")
FetchContent_Declare(
  RED4EXT_SDK
  URL https://github.com/WopsS/RED4ext.SDK/archive/${RED4EXT_SDK_COMMIT}.tar.gz
  URL_HASH SHA256=60b670ceedcff098714b616da5b9be78fbf602598d1c007889e3cfa3973e0fed
  DOWNLOAD_EXTRACT_TIMESTAMP TRUE
)
set(RED4EXT_HEADER_ONLY ON CACHE BOOL "" FORCE)
FetchContent_MakeAvailable(RED4EXT_SDK)
# For check-addresses.py (run by build.ps1): the SDK headers actually compiled.
file(WRITE "${CMAKE_BINARY_DIR}/red4ext_sdk_dir.txt" "${red4ext_sdk_SOURCE_DIR}")

add_library(BreachSolverNative SHARED
  src/Main.cpp
  src/AddressResolver.hpp
  src/Addresses.cpp
  src/Addresses.hpp
  src/BreachInput.cpp
  src/BreachInput.hpp
  src/ModLog.cpp
  src/ModLog.hpp
  src/Pattern.cpp
  src/Pattern.hpp
  src/Radio.cpp
  src/Radio.hpp
  src/Signatures.hpp
  src/Stations.cpp
  src/Stations.hpp
  src/TagMarkers.cpp
  src/TagMarkers.hpp
)

target_link_libraries(BreachSolverNative PRIVATE RED4ext::SDK version)
target_compile_definitions(BreachSolverNative PRIVATE
  WIN32_LEAN_AND_MEAN
  NOMINMAX
  UNICODE
  _UNICODE
  BSN_VERSION="${PROJECT_VERSION}"
)
if(MSVC)
  target_compile_options(BreachSolverNative PRIVATE /W4 /permissive- /utf-8 /EHsc)
endif()
# Our address resolver must be declared before any RED4ext.SDK header in every
# translation unit (see src/AddressResolver.hpp), hence a forced include.
target_compile_options(BreachSolverNative PRIVATE
  "/FI${CMAKE_CURRENT_SOURCE_DIR}/src/AddressResolver.hpp")

# Output: <mod>/red4ext/plugins/BreachSolverNative/BreachSolverNative.dll (git-ignored).
set(BSN_OUTPUT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../red4ext/plugins/BreachSolverNative" CACHE PATH "Plugin output folder")
set_target_properties(BreachSolverNative PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${BSN_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_RELEASE "${BSN_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_RELWITHDEBINFO "${BSN_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_DEBUG "${BSN_OUTPUT_DIR}"
  PDB_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/pdb"
)
