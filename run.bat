@echo off
cd /d "%~dp0"
if exist builds\windows\GZF-Wroclaw.exe (
  start "GZF: Wroclaw" builds\windows\GZF-Wroclaw.exe
  exit /b
)
where godot >nul 2>nul
if not errorlevel 1 (
  godot --path .
  exit /b
)
echo Otworz project.godot w Godot 4.7.2 lub uruchom builds\windows\GZF-Wroclaw.exe.
pause
