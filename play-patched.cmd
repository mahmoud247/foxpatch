@echo off
REM ---------------------------------------------------------------------------
REM  Play GTA VI through foxhound with the simulation-speed patch applied.
REM
REM  - starts the launcher
REM  - waits for the title's image to be mapped
REM  - raises the title's simulation-step cap (1/15 s -> 150 ms) in memory
REM    so the world runs at real speed even below 15 fps
REM
REM  Nothing on disk is changed; the patch lives in RAM only and is gone
REM  when the game exits.  The frame rate is NOT touched.
REM ---------------------------------------------------------------------------
setlocal
set SCRIPT=%~dp0fox-patch.ps1

echo Starting Foxhound...
start "" "I:\foxhound\Foxhound.exe"

echo Waiting for the title, then applying the patch...
powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -CapMs 150 -Rate 0 -WaitSec 900

echo.
echo Done. Close the game and run this again for the next session.
pause
