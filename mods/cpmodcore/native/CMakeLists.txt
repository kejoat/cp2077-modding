# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2026 Johannes Skalla
#
# CPModCore: shared RED4ext plugin of the cp2077-modding mods (up to 0.2.7 named
# BreachSolverNative and shipped with breach-solver). Script modules: CPBreach
# (auto-solve backend, used by breach-solver), CPModLog (file logger for every
# mod), CPRadio (Wwise playback position and seek), CPRadioStations (station state
# and queued announcements) and CPRadioLive (station clocks), used by choombox, and
# CPTagMarkers (tag marker atlas fix, used by better-hacking). Build with native/build.ps1 (MSVC, x64).
# RED4ext.SDK (MIT) is fetched at configure time; pass
# -DFETCHCONTENT_SOURCE_DIR_RED4EXT_SDK=<checkout> to use a local checkout.

cmake_minimum_required(VERSION 3.21)

project(CPModCore VERSION 0.3.2 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

if(NOT CMAKE_SIZEOF_VOID_P EQUAL 8)
  message(FATAL_ERROR "CPModCore must be built for x64.")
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

add_library(CPModCore SHARED
  src/Main.cpp
  src/AddressResolver.hpp
  src/Addresses.cpp
  src/Addresses.hpp
  src/BreachInput.cpp
  src/BreachInput.hpp
  src/LiveClock.hpp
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

target_link_libraries(CPModCore PRIVATE RED4ext::SDK version)
target_compile_definitions(CPModCore PRIVATE
  WIN32_LEAN_AND_MEAN
  NOMINMAX
  UNICODE
  _UNICODE
  CPMC_VERSION="${PROJECT_VERSION}"
  CPMC_VERSION_MAJOR=${PROJECT_VERSION_MAJOR}
  CPMC_VERSION_MINOR=${PROJECT_VERSION_MINOR}
  CPMC_VERSION_PATCH=${PROJECT_VERSION_PATCH}
)
if(MSVC)
  target_compile_options(CPModCore PRIVATE /W4 /permissive- /utf-8 /EHsc)
endif()
# Our address resolver must be declared before any RED4ext.SDK header in every
# translation unit (see src/AddressResolver.hpp), hence a forced include.
target_compile_options(CPModCore PRIVATE
  "/FI${CMAKE_CURRENT_SOURCE_DIR}/src/AddressResolver.hpp")

# Output: <mod>/red4ext/plugins/CPModCore/CPModCore.dll (git-ignored).
set(CPMC_OUTPUT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../red4ext/plugins/CPModCore" CACHE PATH "Plugin output folder")
set_target_properties(CPModCore PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY "${CPMC_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_RELEASE "${CPMC_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_RELWITHDEBINFO "${CPMC_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_DEBUG "${CPMC_OUTPUT_DIR}"
  PDB_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/pdb"
)

# The station clock rules on plain buffers (no game, no SDK): configure with
# -DCPMC_BUILD_TESTS=ON, build, run LiveClockTest.
option(CPMC_BUILD_TESTS "Build native/tests" OFF)
if(CPMC_BUILD_TESTS)
  add_executable(LiveClockTest tests/LiveClockTest.cpp)
  if(MSVC)
    target_compile_options(LiveClockTest PRIVATE /W4 /permissive- /utf-8 /EHsc)
  endif()
endif()
