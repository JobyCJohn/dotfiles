@echo off
rem Alacritty shell: attach to the WSL tmux "main" session.
rem cmd.exe instead of pwsh -NoProfile saves ~700 ms per launch.
rem Panes (Windows pwsh via interop) inherit this PATH, so {{PATH_DROP}} is dropped here.
rem %VAR:x=y% replacement is case-insensitive; it runs twice to catch adjacent duplicates.
setlocal DisableDelayedExpansion
set "PATH=;%PATH%;"
set "PATH=%PATH:;{{PATH_DROP}}\;=;%"
set "PATH=%PATH:;{{PATH_DROP}};=;%"
set "PATH=%PATH:;{{PATH_DROP}}\;=;%"
set "PATH=%PATH:;{{PATH_DROP}};=;%"
set "PATH=%PATH:~1,-1%"
for %%I in (.) do set "WINDOW_NAME=%%~nxI"
"%SystemRoot%\System32\wsl.exe" --exec tmux new-session -A -s main -n "%WINDOW_NAME%"
exit /b %ERRORLEVEL%
