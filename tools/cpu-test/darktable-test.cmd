@echo off
rem starts this test version with its own settings and library, next to this file
start "" "%~dp0bin\darktable.exe" --configdir "%~dp0test-data\config" --cachedir "%~dp0test-data\cache"
