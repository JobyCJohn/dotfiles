@echo off
rem Alacritty shell: attach to the native Windows Zellij "main" session (created if missing).
setlocal DisableDelayedExpansion
cd /d "%USERPROFILE%" || exit /b 1
if defined DOTFILES_PATH_DROP call "%~dp0drop-path.cmd"
set "PATH=%APPDATA%\Zellij\config;%PATH%"
rem The pane shell (pwsh -NoLogo wrapper) is set by default_shell in zellij\config.kdl.
where zellij.exe >nul 2>nul
if errorlevel 1 goto local_zellij
zellij.exe attach --create main
exit /b %ERRORLEVEL%
:local_zellij
"%LOCALAPPDATA%\Zellij\zellij.exe" attach --create main
exit /b %ERRORLEVEL%
