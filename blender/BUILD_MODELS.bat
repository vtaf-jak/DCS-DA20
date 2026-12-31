@echo off
rem Builds DA20-C1.edm, DA20-C1-wreck.edm and Cockpit_DA20-C1.edm from your copy of the CGTrader "Diamond DA20 N227" model
rem (diamond.blend) with Blender + the ED EDM exporter add-on.
rem Usage: double-click, or  BUILD_MODELS.bat "D:\Saved Games\DCS\Mods\aircraft\DA20-C1" "D:\models\diamond.blend"
setlocal enabledelayedexpansion

set "MODDIR=%USERPROFILE%\Saved Games\DCS\Mods\aircraft\DA20-C1"
if not exist "%MODDIR%" set "MODDIR=%USERPROFILE%\Saved Games\DCS.openbeta\Mods\aircraft\DA20-C1"
if not "%~1"=="" set "MODDIR=%~1"
set "SRC=%USERPROFILE%\Downloads\aircraft-diamond-da20-n227\diamond.blend"
if not "%~2"=="" set "SRC=%~2"

set "BLENDER="
for /d %%D in ("%ProgramFiles%\Blender Foundation\Blender*") do (
    if exist "%%D\blender.exe" set "BLENDER=%%D\blender.exe"
)
if defined BLENDER_EXE set "BLENDER=%BLENDER_EXE%"

if not defined BLENDER (
    echo Blender not found in "%ProgramFiles%\Blender Foundation".
    echo Set BLENDER_EXE to the full path of blender.exe and run again.
    pause
    exit /b 1
)
if not exist "%MODDIR%" (
    echo Mod folder not found: "%MODDIR%"
    pause
    exit /b 1
)
if not exist "%SRC%" (
    echo The purchased model was not found: "%SRC%"
    echo Pass its path as the second argument.
    pause
    exit /b 1
)

echo Blender : %BLENDER%
echo Mod     : %MODDIR%
echo Model   : %SRC%
"%BLENDER%" --background --python "%~dp0build_n227.py" -- --mod "%MODDIR%" --src "%SRC%"
echo.
if exist "%MODDIR%\Shapes\DA20-C1.edm" (echo OK: %MODDIR%\Shapes\DA20-C1.edm) else (echo MISSING: exterior model - see messages above)
if exist "%MODDIR%\Shapes\DA20-C1-wreck.edm" (echo OK: %MODDIR%\Shapes\DA20-C1-wreck.edm) else (echo MISSING: wreck model - see messages above)
if exist "%MODDIR%\Cockpit\Shapes\Cockpit_DA20-C1.edm" (echo OK: %MODDIR%\Cockpit\Shapes\Cockpit_DA20-C1.edm) else (echo MISSING: cockpit model - see messages above)
pause
