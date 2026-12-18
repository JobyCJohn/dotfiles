@echo off
rem post_command_discovery_hook: stdout replaces the command Zellij saves for a pane.
rem The pwsh started by pwsh-nologo.cmd is the shell itself, not a command; print nothing
rem so the pane is restored as a plain shell instead of "Waiting to run".
rem Only delayed expansion (!c!) touches the command: with %...%, & or | in it would run.
setlocal EnableDelayedExpansion
set "c=!RESURRECT_COMMAND!"
if not defined c exit /b 0
set "n=!c:"=!"
set "n=!n: =!"
if /i "!n!"=="C:\ProgramFiles\PowerShell\7\pwsh.exe-NoLogo" exit /b 0
echo(!c!
