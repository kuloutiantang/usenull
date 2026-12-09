@echo off
rem Author: Eden <2864416415@qq.com>
cd /d "%~dp0"
where use-all >nul 2>nul
if errorlevel 1 (
    echo [ERROR] use-all not found in PATH.
    echo Install usenull or add its folder to PATH, then run use-all once.
    pause
    exit /b 1
)
use-all -StartAgent %*
