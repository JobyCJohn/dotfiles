@echo off
rem Alacritty shell: attach to the native Windows Zellij "main" session (created if missing).
rem Panes inherit this PATH, so {{PATH_DROP}} is dropped here.
rem %VAR:x=y% replacement is case-insensitive; it runs twice to catch adjacent duplicates.
setlocal DisableDelayedExpansion
set "PATH=;%PATH%;"
set "PATH=%PATH:;{{PATH_DROP}}\;=;%"
set "PATH=%PATH:;{{PATH_DROP}};=;%"
set "PATH=%PATH:;{{PATH_DROP}}\;=;%"
set "PATH=%PATH:;{{PATH_DROP}};=;%"
set "PATH=%PATH:~1,-1%"
rem The pane shell (pwsh -NoLogo wrapper) is set by default_shell in zellij\config.kdl.
"%LOCALAPPDATA%\Zellij\zellij.exe" attach --create main
exit /b %ERRORLEVEL%
