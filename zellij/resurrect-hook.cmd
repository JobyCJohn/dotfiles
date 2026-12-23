@echo off
rem post_command_discovery_hook: stdout replaces the command Zellij saves for a pane.
rem Suppress pwsh started with -NoLogo so it restores as a shell rather than "Waiting to run".
setlocal EnableDelayedExpansion

set "c=!RESURRECT_COMMAND!"
if not defined c exit /b 0

rem Normalize quotes, slashes, and whitespace for shell-launch detection
set "n=!c:"=!"
set "n=!n: =!"
set "n=!n:/=\!"

if /i "!n!"=="pwsh.exe-NoLogo" exit /b 0
if /i "!n!"=="pwsh-NoLogo" exit /b 0

set "tail=!n:~-16!"
if /i "!tail!"=="\pwsh.exe-NoLogo" exit /b 0

echo(!c!