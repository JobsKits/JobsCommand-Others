@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
powershell.exe -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0【WindowsOS】JobsKeyboardRecorder.ps1" %*
set "jobs_exit=%errorlevel%"
if not "%jobs_exit%"=="0" (
    powershell.exe -NoLogo -NoProfile -NonInteractive -Command "$n=$env:jobs_exit; $color=if($n -eq '0'){'Green'}else{'Red'}; if([Console]::IsOutputRedirected -or (Test-Path Env:NO_COLOR) -or $env:PLAIN_OUTPUT -eq '1' -or $env:TERM -eq 'dumb'){Write-Host ('Failed. Exit code: '+$n+'')}else{Write-Host 'Failed. Exit code: ' -NoNewline; Write-Host $n -ForegroundColor $color}" || echo Failed. Exit code: %jobs_exit%
)
if "%~1"=="" pause
exit /b %jobs_exit%
