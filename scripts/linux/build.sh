#!/usr/bin/env bash
# Build test_ArchiveEngine (which compiles the sibling src_ArchiveEngine) and run its tests on Linux.
# Moved here from src_ArchiveEngine/scripts/linux: build scripts are per platform and do not belong in src_.
# Needs cmake, a C++17 compiler and network access (arc_archive downloads libarchive 3.7.4 at build time).
# Not how consumers use the engine: they add_subdirectory() src_ArchiveEngine themselves.
set -e

root="$(cd "$(dirname "$0")/../.." && pwd)"
build="${1:-$root/build}"

cmake -S "$root" -B "$build" -DCMAKE_BUILD_TYPE=Debug
cmake --build "$build" -j"$(nproc)"
ctest --test-dir "$build" --output-on-failure

echo
echo "Done: $build (arc_util, arc_fs, arc_archive and the tests)"
echo "net/tag stay OFF: they need a curl / TagLib already in scope (see src_ArchiveEngine/net and tag CMakeLists.txt)."
