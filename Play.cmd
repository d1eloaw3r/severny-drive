@echo off
cd /d "%~dp0"
if not exist "runtime.exe" (
    powershell.exe -NoProfile -File "%~dp0tools\setup.ps1"
    if errorlevel 1 (
        echo Could not install Godot. See README.md for manual setup.
        pause
        exit /b 1
    )
)
if /i "%~1"=="--check" (
    start "" /wait "runtime.exe" --headless --path . --script res://tools/check.gd
    exit /b
)
start "" "runtime.exe" --path .
