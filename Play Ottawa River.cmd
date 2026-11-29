@echo off
setlocal
set "river_root=%~dp0"
set "river_engine=%river_root%..\build\godot\Godot_v4.7.2-stable_win64_console.exe"
if not exist "%river_engine%" (
    echo Godot 4.7.2 is missing from the shared build\godot folder.
    pause
    exit /b 1
)
set "river_appdata=%river_root%.runtime\appdata"
if not exist "%river_appdata%" mkdir "%river_appdata%"
set "APPDATA=%river_appdata%"
start "" /D "%river_root%" "%river_engine%" --path "%river_root%godot-cove"
