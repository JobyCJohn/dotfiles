@echo off
if not defined DOTFILES_PATH_DROP exit /b 0
for /f "usebackq eol=| delims=" %%P in (`powershell.exe -NoProfile -Command "$d=$env:DOTFILES_PATH_DROP.TrimEnd([char]92); ($env:PATH -split ';' | Where-Object { $_.TrimEnd([char]92) -ine $d }) -join ';'"`) do set "PATH=%%P"
