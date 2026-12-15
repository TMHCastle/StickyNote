@echo off
rem Build Windows release and package an Inno Setup installer.
rem Requires: Flutter SDK on PATH, Inno Setup 6 (ISCC.exe).
setlocal

cd /d "%~dp0.."

call flutter pub get
if errorlevel 1 exit /b 1

call flutter build windows --release
if errorlevel 1 exit /b 1

set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" set "ISCC=%ProgramFiles%\Inno Setup 6\ISCC.exe"
if not exist "%ISCC%" (
  echo [ERROR] Inno Setup 6 not found. Install it from https://jrsoftware.org/isdl.php
  exit /b 1
)

"%ISCC%" "%~dp0StickyNote.iss"
if errorlevel 1 exit /b 1

echo.
echo Installer written to dist\StickyNote_Setup_*.exe
endlocal
