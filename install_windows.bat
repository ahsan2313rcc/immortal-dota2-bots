@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul

echo ========================================================
echo   ImmortalAI - Dota 2 Local Dev Script Installer
echo ========================================================
echo.

set "SRC_BOTS=%~dp0bots"
if not exist "%SRC_BOTS%\hero_selection.lua" (
    echo [ERROR] Could not find "%SRC_BOTS%\hero_selection.lua"!
    echo Please run this script from the extracted immortal_dota2_bots folder.
    pause
    exit /b 1
)

set "VSCRIPTS_DIR="
for %%D in (
    "C:\Program Files (x86)\Steam\steamapps\common\dota 2 beta\game\dota\scripts\vscripts"
    "C:\Program Files\Steam\steamapps\common\dota 2 beta\game\dota\scripts\vscripts"
    "D:\SteamLibrary\steamapps\common\dota 2 beta\game\dota\scripts\vscripts"
    "D:\Steam\steamapps\common\dota 2 beta\game\dota\scripts\vscripts"
    "E:\SteamLibrary\steamapps\common\dota 2 beta\game\dota\scripts\vscripts"
    "F:\SteamLibrary\steamapps\common\dota 2 beta\game\dota\scripts\vscripts"
) do (
    if exist "%%~D" (
        set "VSCRIPTS_DIR=%%~D"
        goto :found
    )
)

echo Could not auto-detect your Dota 2 installation folder.
echo In Steam: Right-click Dota 2 -^> Manage -^> Browse local files.
echo Paste the full path to your "dota 2 beta" folder below:
set /p "DOTA_ROOT=Dota 2 folder path: "
set "DOTA_ROOT=%DOTA_ROOT:"=%"
set "VSCRIPTS_DIR=%DOTA_ROOT%\game\dota\scripts\vscripts"

if not exist "%VSCRIPTS_DIR%" (
    echo [ERROR] Folder not found: "%VSCRIPTS_DIR%"
    pause
    exit /b 1
)

:found
echo Found Dota 2 vscripts folder:
echo   %VSCRIPTS_DIR%
echo.

set "TARGET_BOTS=%VSCRIPTS_DIR%\bots"
if exist "%TARGET_BOTS%" (
    for /f "tokens=2 delims==" %%I in ('wmic os get localdatetime /value 2^>nul') do set "DT=%%I"
    set "STAMP=!DT:~0,8!_!DT:~8,6!"
    if "!STAMP!"=="_" set "STAMP=%RANDOM%"
    echo Backing up existing "bots" folder to "bots_backup_!STAMP!"...
    ren "%TARGET_BOTS%" "bots_backup_!STAMP!"
    if errorlevel 1 (
        echo [ERROR] Could not rename existing bots folder. Close Dota 2 first and retry!
        pause
        exit /b 1
    )
)

echo Copying ImmortalAI bots into "%TARGET_BOTS%"...
xcopy "%SRC_BOTS%" "%TARGET_BOTS%" /E /I /Y /Q >nul

if exist "%TARGET_BOTS%\hero_selection.lua" (
    echo.
    echo ========================================================
    echo   INSTALL SUCCEEDED!
    echo ========================================================
    echo Verified: "%TARGET_BOTS%\hero_selection.lua"
    echo.
    echo HOW TO PLAY IN DOTA 2:
    echo   1. Open Dota 2 -^> Play Dota -^> Custom Lobbies -^> Create
    echo   2. Click "Edit" on the lobby:
    echo        * Server Location : Local Host  ^(REQUIRED!^)
    echo        * Fill Empty Slots With Bots : Checked
    echo        * Radiant Bots    : Local Dev Script
    echo        * Dire Bots       : Local Dev Script
    echo        * Bot Difficulty  : Unfair
    echo   3. Start Match! Bots will appear as Immortal.* and Nemesis.*
    echo.
) else (
    echo [ERROR] Install verification failed. Please check permissions.
)

pause
