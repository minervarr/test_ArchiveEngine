@echo off
REM Build test_ArchiveEngine (which compiles the sibling src_ArchiveEngine) and run its tests on Windows.
REM Moved from src_ArchiveEngine\scripts\windows. See scripts\linux\build.sh for the explanation (MSVC + Ninja here).
setlocal
cd /d "%~dp0..\.."

cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build
ctest --test-dir build --output-on-failure

echo.
echo Done: build\ (arc_util, arc_fs, arc_archive and the tests)
endlocal
