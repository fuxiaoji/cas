@echo off
setlocal
set "CAS_GODOT_DIR=D:\downloads\Godot_v4.7.2-stable_win64.exe"
set "CAS_GODOT=%CAS_GODOT_DIR%\Godot_v4.7.2-stable_win64.exe"
set "CAS_GODOT_CONSOLE=%CAS_GODOT_DIR%\Godot_v4.7.2-stable_win64_console.exe"
set "CAS_SIM_PATH="
set "CAS_WORLD3D=1"
if not exist "%CAS_GODOT%" goto failed
if not exist "%~dp0godot\bin\core-current.json" goto failed
if not exist "%~dp0artifacts" mkdir "%~dp0artifacts"
"%CAS_GODOT_CONSOLE%" --headless --path "%~dp0godot" --editor --import --quit > "%~dp0artifacts\first-five-launch-import.log" 2>&1
if errorlevel 1 goto failed
findstr /B /C:"SCRIPT ERROR:" /C:"ERROR:" "%~dp0artifacts\first-five-launch-import.log" >nul
if not errorlevel 1 goto failed
if /I "%~1"=="--check" exit /b 0
start "CAS First Five" "%CAS_GODOT%" --path "%~dp0godot" res://scenes/first_five_boot.tscn
exit /b 0
:failed
echo CAS First Five could not launch. See artifacts\first-five-launch-import.log.
if /I "%~1"=="--check" exit /b 1
pause
exit /b 1
