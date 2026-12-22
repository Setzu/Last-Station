@echo off
setlocal
if not defined GODOT set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.1-stable_win64.exe\Godot_v4.7.1-stable_win64.exe"
if not exist "%GODOT%" set "GODOT=godot.exe"
if not exist "%~dp0game\.godot\global_script_class_cache.cfg" "%GODOT%" --headless --path "%~dp0game" --import
start "" "%GODOT%" --path "%~dp0game"
