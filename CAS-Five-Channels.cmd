@echo off
setlocal
if not defined CAS_GODOT for %%G in (godot.exe godot4.exe) do if not "%%~$PATH:G"=="" set "CAS_GODOT=%%~$PATH:G"
if not defined CAS_GODOT for %%G in ("%~d0\downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe") do if exist "%%~fG" set "CAS_GODOT=%%~fG"
if not exist "%CAS_GODOT%" (
  echo Set CAS_GODOT to your Godot 4.7 executable, then retry.
  if /I not "%~1"=="--check" pause
  exit /b 1
)
if /I "%~1"=="--check" (
  "%CAS_GODOT%" --headless --path "%~dp0godot" --script res://scripts/forks/preview.gd -- --check-chapter
  exit /b
)
start "CAS Five Channels" "%CAS_GODOT%" --path "%~dp0godot" --script res://scripts/forks/preview.gd
