@echo off
title Alexandria Drive - Install-Doomsday
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0kit\windows\install.ps1" %*
if errorlevel 1 pause
