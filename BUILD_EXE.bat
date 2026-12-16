@echo off
REM Builds build\CONFLICT.exe. Requires Godot 4.3+ and its export templates (Editor > Manage Export Templates).
if "%GODOT%"=="" set GODOT=Godot_v4.3-stable_win64.exe
if not exist "%~dp0build" mkdir "%~dp0build"
"%GODOT%" --headless --path "%~dp0" --export-release "Windows Desktop" "%~dp0build\CONFLICT.exe"
echo Done: build\CONFLICT.exe
pause
