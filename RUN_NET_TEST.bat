@echo off
REM Two-process multiplayer test on this PC (host + client via 127.0.0.1).
REM Set GODOT to your Godot 4.3 executable, e.g.  set GODOT=C:\Godot\Godot_v4.3-stable_win64.exe
if "%GODOT%"=="" set GODOT=godot
start "host" /b "%GODOT%" --headless --path "%~dp0" res://tests/net_test.tscn -- host "%TEMP%\net_host.json"
timeout /t 4 >nul
"%GODOT%" --headless --path "%~dp0" res://tests/net_test.tscn -- client "%TEMP%\net_client.json"
timeout /t 10 >nul
type "%TEMP%\net_host.json"
echo.
type "%TEMP%\net_client.json"
pause
