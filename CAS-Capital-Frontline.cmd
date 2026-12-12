@echo off
setlocal
set "CAS_GODOT_DIR=D:\downloads\Godot_v4.7.2-stable_win64.exe"
set "CAS_GODOT=%CAS_GODOT_DIR%\Godot_v4.7.2-stable_win64.exe"
set "CAS_GODOT_CONSOLE=%CAS_GODOT_DIR%\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%CAS_GODOT%" (
  echo Godot executable is missing.
  exit /b 1
)
"%CAS_GODOT_CONSOLE%" --headless --path "%~dp0godot" --editor --import --quit
if errorlevel 1 exit /b 1
start "CAS Capital Frontline" "%CAS_GODOT%" --path "%~dp0godot" --resolution 1600x900 res://scenes/demos/capital_frontline_trial.tscn
endlocal
