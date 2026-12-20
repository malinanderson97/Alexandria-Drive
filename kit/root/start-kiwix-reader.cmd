@echo off
title Doomsday - start-kiwix-reader
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0kit\windows\start-kiwix-reader.ps1" %*
if errorlevel 1 pause
