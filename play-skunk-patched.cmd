@echo off
setlocal EnableExtensions

:: -----------------------------------------------------------
::  Play GTA VI through Skunk 0.3.2 with the simulation-speed patch.
::
::  Drop this file AND fox-patch.ps1 in the same folder (anywhere),
::  then double-click.  It finds skunk.exe next to this script or
::  in your GTA dump folder, launches it, and applies the 150 ms
::  simulation cap automatically.
:: -----------------------------------------------------------

set "SCRIPT=%~dp0fox-patch.ps1"

:: Auto-detect skunk.exe in the dump folder next to this script,
:: or in common locations
set "SKUNK="
for %%D in (C D E F G H I J K L M N O P Q R S T U V W X Y Z) do (
    if exist "%%D:\GTA6.Xbox.v1.0.2.1-CYBERLEEK\skunk.exe" set "SKUNK=%%D:\GTA6.Xbox.v1.0.2.1-CYBERLEEK\skunk.exe"
    if exist "%%D:\GTA6\skunk.exe" set "SKUNK=%%D:\GTA6\skunk.exe"
    if exist "%~dp0skunk.exe" set "SKUNK=%~dp0skunk.exe"
)

if not defined SKUNK (
    echo.
    echo ERROR: Could not find skunk.exe automatically.
    echo Place skunk.exe in your GTA dump folder or next to this script.
    echo.
    pause
    exit /b 1
)

if not exist "%SCRIPT%" (
    echo.
    echo ERROR: fox-patch.ps1 not found next to this script.
    echo Place both files in the same folder.
    echo.
    pause
    exit /b 1
)

:: Skunk environment (8 GB VRAM / 16 GB RAM / RTX 20-series)
set "VICTORY_STREAMLINE_DIR=J:\streamline-sdk-v2.14.16\bin\x64"
set "VICTORY_DLSS=1"
set "VICTORY_DLSS_MODE=quality"
set "VICTORY_FRAMEGEN=0"
set "VICTORY_CACHE_DIR=J:\skunk-cache"

echo Launching Skunk: %SKUNK%
start "" "%SKUNK%"

echo Waiting for the title, then applying the simulation cap...
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -CapMs 150 -Rate 0 -WaitSec 900

echo.
echo Done. Close the game and run this again for the next session.
pause
