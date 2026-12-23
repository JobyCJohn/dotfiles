@echo off
rem Zellij default_shell expects an executable path rather than extra args, so this wrapper adds -NoLogo.
rem resurrect-hook.cmd filters out the resulting pwsh -NoLogo invocation during session save.

where pwsh.exe >nul 2>nul
if not errorlevel 1 (
    pwsh.exe -NoLogo %*
    exit /b %ERRORLEVEL%
)

if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" (
    "%ProgramFiles%\PowerShell\7\pwsh.exe" -NoLogo %*
    exit /b %ERRORLEVEL%
)

if exist "%LocalAppData%\Microsoft\WindowsApps\pwsh.exe" (
    "%LocalAppData%\Microsoft\WindowsApps\pwsh.exe" -NoLogo %*
    exit /b %ERRORLEVEL%
)

echo pwsh.exe not found on PATH or in standard PowerShell 7 locations >&2
exit /b 1