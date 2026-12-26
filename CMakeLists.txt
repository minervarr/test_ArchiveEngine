# SPDX-License-Identifier: AGPL-3.0-only
# test-archive-engine: the arc_fs assert-based tests of archive_engine.
# The engine lives in a SIBLING repository (src-archive-engine); the documentation in doc-archive-engine.
# Nothing is nested; override the path with the cache variable below.
#
#   cmake -S test-archive-engine -B build -G Ninja && cmake --build build && ctest --test-dir build
cmake_minimum_required(VERSION 3.22.1)
project(archive_engine_tests LANGUAGES C CXX)

set(ARC_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../src-archive-engine" CACHE PATH
    "Path of the archive_engine repository (src-archive-engine)")
set(ARC_DOC_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../doc-archive-engine" CACHE PATH
    "Path of the archive_engine documentation repository (doc-archive-engine); informational only")

get_filename_component(ARC_SRC_DIR "${ARC_SRC_DIR}" ABSOLUTE BASE_DIR "${CMAKE_BINARY_DIR}")
if(NOT EXISTS "${ARC_SRC_DIR}/core/CMakeLists.txt")
  message(FATAL_ERROR
    "test-archive-engine: the engine (src-archive-engine) was not found at '${ARC_SRC_DIR}'.\n"
    "Clone/place src-archive-engine next to test-archive-engine, or pass -DARC_SRC_DIR=/path/to/src-archive-engine.")
endif()

# The tests rely on assert(); they #undef NDEBUG themselves, but default to Debug like the original.
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Debug CACHE STRING "" FORCE)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# Engine modules: the library defaults (util, fs, archive ON; net, tag OFF - they need a curl/TagLib
# in scope). arc_archive downloads libarchive at configure/build time; pass -DARC_BUILD_ARCHIVE=OFF offline.
add_subdirectory("${ARC_SRC_DIR}/core" "${CMAKE_CURRENT_BINARY_DIR}/core")

enable_testing()
# Plain assert() programs, no framework. Target names and executable names as in the original.
foreach(t paths_test walk_test media_index_test list_test)
  add_executable(arc_${t} tests/${t}.cc)
  target_link_libraries(arc_${t} PRIVATE arc_fs)
  set_target_properties(arc_${t} PROPERTIES OUTPUT_NAME ${t})
  add_test(NAME arc_${t} COMMAND arc_${t})
endforeach()

# arc_util: md5 / base64 against the Lean model (lean/), plus the pre-optimisation md5 as an oracle.
add_executable(arc_md5_base64_test tests/md5_base64_test.cc tests/md5_reference.cc)
target_link_libraries(arc_md5_base64_test PRIVATE arc_util)
add_test(NAME arc_md5_base64_test COMMAND arc_md5_base64_test)
# not a test: timing of the optimised md5 against the original
add_executable(arc_md5_bench EXCLUDE_FROM_ALL tests/md5_bench.cc tests/md5_reference.cc)
target_link_libraries(arc_md5_bench PRIVATE arc_util)
target_compile_options(arc_md5_bench PRIVATE -O2)
