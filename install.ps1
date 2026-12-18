<#
Links the terminal setup in this repo into place:
  Alacritty -> launch-zellij.cmd -> native Zellij (session "main") -> every pane runs Windows pwsh.
  Run `wsl` in a pane for Linux (zsh); WSL tmux is retired.
  - %APPDATA%\alacritty\*  (each file)       -> alacritty\
  - %APPDATA%\Zellij\config (folder)         -> zellij\  (config.kdl, keybinds\tmux.kdl)
  - Documents\PowerShell\<profile>           -> terminal-pwsh\Microsoft.PowerShell_profile.ps1
  - ~\.oh-my-posh\spaceship.omp.json        -> oh-my-posh\  (prompt; sets the tab title to the folder)
  - oh-my-posh.exe from the GitHub release, not the winget MSIX (oh-my-posh\install-omp.ps1; re-run to update)
  - WSL (via wsl\install.sh, asks for sudo):  zsh + oh-my-posh + nvim, ~/.zshrc -> zsh\,
    ~/.config/nvim -> the Windows nvim config; see the header of wsl\install.sh
  - HKCU Run "WSL-tmux-prestart" is removed: WSL and tmux no longer start at logon
nvim is not handled here (separate repo).

Needs Developer Mode (symlinks without admin), PowerShell 7, WSL (Ubuntu), Alacritty.
Existing files are renamed to *.bak-<timestamp>, never deleted. Safe to re-run.
#>
param([string]$Distro = 'Ubuntu')
$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

$devMode = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense -eq 1
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
if (-not ($devMode -or $isAdmin)) { throw 'Creating symlinks needs Developer Mode (Settings > System > For developers) or an elevated shell.' }

function Set-Link([string]$Path, [string]$Target) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -eq 'SymbolicLink' -and $item.Target -eq $Target) { "ok      $Path"; return }
    if ($item) {
        Rename-Item -LiteralPath $Path -NewName "$($item.Name).bak-$stamp"
        "backup  $Path -> $($item.Name).bak-$stamp"
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    New-Item -ItemType SymbolicLink -Path $Path -Target $Target | Out-Null
    "linked  $Path -> $Target"
}

# Per file, not the folder: a running Alacritty locks %APPDATA%\alacritty. Re-run after adding files.
$alacritty = Join-Path $repo 'alacritty'
Get-ChildItem $alacritty -Recurse -File | ForEach-Object {
    Set-Link (Join-Path $env:APPDATA ('alacritty' + $_.FullName.Substring($alacritty.Length))) $_.FullName
}
# Whole folder, so whatever Zellij writes there (settings screen, new keybind presets) lands in the repo.
Set-Link (Join-Path $env:APPDATA 'Zellij\config') (Join-Path $repo 'zellij')
$profilePath = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
Set-Link $profilePath (Join-Path $repo 'terminal-pwsh\Microsoft.PowerShell_profile.ps1')
Set-Link (Join-Path $HOME '.oh-my-posh\spaceship.omp.json') (Join-Path $repo 'oh-my-posh\spaceship.omp.json')
& (Join-Path $repo 'oh-my-posh\install-omp.ps1')

$wslRepo = (& wsl.exe -d $Distro -e wslpath -a $repo.Replace('\', '/')).Trim()
if ($LASTEXITCODE -ne 0 -or -not $wslRepo) { throw "WSL distro '$Distro' is not available." }
& wsl.exe -d $Distro -e bash "$wslRepo/wsl/install.sh" $stamp
if ($LASTEXITCODE -ne 0) { throw 'wsl/install.sh failed.' }

# Zellij runs natively, so the old WSL + tmux logon pre-start is no longer wanted.
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (Get-ItemProperty $run -Name 'WSL-tmux-prestart' -ErrorAction SilentlyContinue) {
    Remove-ItemProperty $run -Name 'WSL-tmux-prestart'
    'removed logon pre-start'
} else {
    'ok      no logon pre-start'
}
