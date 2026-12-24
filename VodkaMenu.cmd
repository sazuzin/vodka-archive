@echo off
setlocal
rem SPDX-License-Identifier: MIT
rem Use an absolute system location. This menu never requests elevation itself.
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" (
    "%ProgramFiles%\PowerShell\7\pwsh.exe" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -STA -File "%~dp0VodkaMenu.ps1"
) else (
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -STA -File "%~dp0VodkaMenu.ps1"
)
set "result=%errorlevel%"
pause
exit /b %result%
