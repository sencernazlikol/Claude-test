@echo off
rem Rahat - baslatici (cift tikla)
set "SCRIPT=%~dp0Rahat.ps1"
if not exist "%SCRIPT%" set "SCRIPT=%~dp0src\Rahat.ps1"
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%SCRIPT%"
