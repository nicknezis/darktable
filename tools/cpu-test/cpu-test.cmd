@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0cpu-test\cpu-test.ps1" %*
pause
