@echo off
rem Quicktype - invoke the paired, reviewed PowerShell file with a process-only policy.
setlocal DisableDelayedExpansion
set "entry=%~dpn0.ps1"
set "shell=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "shell=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%entry%" goto missing
if not exist "%shell%" goto missing
"%shell%" -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%entry%" %*
set "result=%errorlevel%"
if not "%result%"=="0" echo Quicktype failed. Check the message above, file name and execution policy. 1>&2
goto done
:missing
echo Windows PowerShell or the matching .ps1 file is missing. 1>&2
set "result=1"
:done
if "%~1"=="" pause
endlocal & exit /b %result%
