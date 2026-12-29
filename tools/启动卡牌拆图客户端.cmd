@echo off
cd /d "%~dp0.."
py -3 tools\card_parallax_studio.py
if errorlevel 1 pause
