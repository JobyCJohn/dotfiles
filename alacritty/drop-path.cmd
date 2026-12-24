@echo off
setlocal DisableDelayedExpansion
for /f "usebackq eol=| delims=" %%P in (`powershell.exe -NoProfile -NonInteractive -Command "$drop=@('R:\sde_tools\pilots'); if ($env:DOTFILES_PATH_DROP) { $drop += $env:DOTFILES_PATH_DROP.TrimEnd('\') }; ($env:PATH -split ';' | Where-Object { $_ -and ($drop -inotcontains $_.Trim().Trim([char]34).TrimEnd('\')) }) -join ';'"`) do (
    endlocal & set "PATH=%%P" & exit /b 0
)
endlocal
