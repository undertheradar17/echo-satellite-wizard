@echo off
setlocal
set "HERE=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%HERE%Echo-Satellite-Wizard.ps1" -DryRun
endlocal
