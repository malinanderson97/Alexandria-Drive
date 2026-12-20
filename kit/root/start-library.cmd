@echo off
title Alexandria Drive - start-library
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0kit\windows\start-library.ps1" %*
if errorlevel 1 pause
