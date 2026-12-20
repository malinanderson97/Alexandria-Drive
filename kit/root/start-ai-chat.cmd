@echo off
title Alexandria Drive - start-ai-chat
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0kit\windows\start-ai-chat.ps1" %*
if errorlevel 1 pause
