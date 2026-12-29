@echo off
title GUS
cd /d "%~dp0"
if not exist "files\python\python.exe" goto unzip
if not exist "files\brain\gus.brain" goto unzip
"files\python\python.exe" -u "files\gus.py" %*
if errorlevel 1 pause
exit /b

:unzip
echo.
echo   GUS isn't unzipped yet.
echo   Right-click the zip, choose "Extract All", and start GUS.cmd in the new folder.
echo.
pause
