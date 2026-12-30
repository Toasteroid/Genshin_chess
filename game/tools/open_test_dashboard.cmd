@echo off
setlocal
title Genshin Chess Test Scheduler
cd /d "%~dp0.."
node tools\test_scheduler.mjs --open %*
if errorlevel 1 pause
endlocal
