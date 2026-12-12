@echo off
setlocal
set "CAS_GODOT=D:\downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
if not exist "%CAS_GODOT%" (
  echo Godot executable is missing.
  pause
  exit /b 1
)
start "CAS Tactical Board" "%CAS_GODOT%" --path "%~dp0godot" --resolution 1600x900 res://scenes/demos/tactical_board_trial.tscn
endlocal
