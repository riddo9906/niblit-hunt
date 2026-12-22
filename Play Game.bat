@echo off
setlocal
cd /d "%~dp0"
set "GODOT=D:\NiblitAIOS\toolchains\godot\Godot_v4.8-stable_win64.exe"
if not exist "%GODOT%" (
  echo Godot 4.8 was not found at:
  echo   %GODOT%
  echo Edit this file and set GODOT to your Godot 4.8 executable.
  pause
  exit /b 1
)
set "PROJ=%~dp0"
if "%PROJ:~-1%"=="\" set "PROJ=%PROJ:~0,-1%"
echo Starting Niblit Hunt (working title)...
"%GODOT%" --path "%PROJ%" --rendering-driver vulkan
if errorlevel 1 pause
endlocal
