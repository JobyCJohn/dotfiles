@echo off
setlocal DisableDelayedExpansion
call "%~dp0drop-path.cmd"
set "DOTFILES_TMUX_PREPARE=tmux has-session -t =main 2>/dev/null || tmux new-session -d -s main || tmux has-session -t =main"
if defined DOTFILES_WSL_DISTRO goto configured_distro
"%SystemRoot%\System32\wsl.exe" --cd "%USERPROFILE%" --exec bash -c "%DOTFILES_TMUX_PREPARE%"
if not "%ERRORLEVEL%"=="0" exit /b %ERRORLEVEL%
"%SystemRoot%\System32\wsl.exe" --cd "%USERPROFILE%" --exec tmux attach-session -t =main
exit /b %ERRORLEVEL%

:configured_distro
set "PWSH=pwsh.exe"
if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "PWSH=%ProgramFiles%\PowerShell\7\pwsh.exe"
"%PWSH%" -NoLogo -NoProfile -NonInteractive -Command ^
    "$wsl = Join-Path $env:SystemRoot 'System32\wsl.exe';" ^
    "$wslArgs = @('--distribution', $env:DOTFILES_WSL_DISTRO, '--cd', $env:USERPROFILE, '--exec');" ^
    "& $wsl @wslArgs bash -c $env:DOTFILES_TMUX_PREPARE;" ^
    "if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE };" ^
    "& $wsl @wslArgs tmux attach-session -t '=main'; exit $LASTEXITCODE"
exit /b %ERRORLEVEL%
