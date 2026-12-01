@echo off
setlocal EnableExtensions

:: -----------------------------------------------------------
::  Play GTA VI through foxhound with the simulation-speed patch.
::
::  Drop this file AND fox-patch.ps1 in the same folder (anywhere),
::  then double-click.  It finds Foxhound.exe automatically on any
::  drive letter C:-Z:.
:: -----------------------------------------------------------

set "SCRIPT=%~dp0fox-patch.ps1"

:: Auto-detect Foxhound.exe on any drive
set "FOXHOUND="
for %%D in (C D E F G H I J K L M N O P Q R S T U V W X Y Z) do (
    if exist "%%D:\foxhound\Foxhound.exe" set "FOXHOUND=%%D:\foxhound\Foxhound.exe"
    if exist "%%D:\Games\foxhound\Foxhound.exe" set "FOXHOUND=%%D:\Games\foxhound\Foxhound.exe"
    if exist "%%D:\Games\GTA6\foxhound\Foxhound.exe" set "FOXHOUND=%%D:\Games\GTA6\foxhound\Foxhound.exe"
)

if not defined FOXHOUND (
    echo.
    echo ERROR: Could not find Foxhound.exe automatically.
    echo Edit this script and set the FOXHOUND path manually.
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

echo Starting Foxhound: %FOXHOUND%
start "" "%FOXHOUND%"

echo Waiting for the title, then applying the simulation cap...
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -CapMs 150 -Rate 0 -WaitSec 900

echo.
echo Done. Close the game and run this again for the next session.
pause
