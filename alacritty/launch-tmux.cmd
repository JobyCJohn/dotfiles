@echo off
rem Alacritty shell: attach to the WSL tmux "main" session.
rem cmd.exe instead of pwsh -NoProfile saves ~700 ms per launch.
setlocal DisableDelayedExpansion
if defined DOTFILES_PATH_DROP call "%~dp0drop-path.cmd"
for %%I in (.) do set "WINDOW_NAME=%%~nxI"
"%SystemRoot%\System32\wsl.exe" --exec tmux new-session -A -s main -n "%WINDOW_NAME%"
exit /b %ERRORLEVEL%
