@echo off
REM Runs the automated test-suite. Set GODOT to the path of your Godot 4.3+ executable.
if "%GODOT%"=="" set GODOT=Godot_v4.3-stable_win64.exe
"%GODOT%" --headless --fixed-fps 60 --path "%~dp0" res://tests/test_runner.tscn
pause
