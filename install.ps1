<#
Links the terminal setup in this repo into place:
  Alacritty -> launch-tmux.cmd -> WSL tmux (session "main") -> every pane runs Windows pwsh.
  - %APPDATA%\alacritty\*  (each file)       -> alacritty\
  - Documents\PowerShell\<profile>           -> terminal-pwsh\Microsoft.PowerShell_profile.ps1
  - WSL ~/.tmux.conf, ~/.local/bin/tmux-*    -> tmux\   (via wsl\install.sh)
  - HKCU Run "WSL-tmux-prestart": starts WSL + tmux hidden at logon
nvim is not handled here (separate repo).

Needs Developer Mode (symlinks without admin), PowerShell 7, WSL with tmux, Alacritty.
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
$profilePath = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
Set-Link $profilePath (Join-Path $repo 'terminal-pwsh\Microsoft.PowerShell_profile.ps1')

$wslRepo = (& wsl.exe -d $Distro -e wslpath -a $repo.Replace('\', '/')).Trim()
if ($LASTEXITCODE -ne 0 -or -not $wslRepo) { throw "WSL distro '$Distro' is not available." }
& wsl.exe -d $Distro -e bash "$wslRepo/wsl/install.sh" $stamp
if ($LASTEXITCODE -ne 0) { throw 'wsl/install.sh failed.' }

# Pre-start: wslg.exe is windowless and needs the "--" form (--exec makes it exit -1).
# "sleep infinity" keeps a WSL client connected; the pwsh panes survive closing Alacritty
# only while the tmux server is owned by this client, not by Alacritty's wsl.exe.
$wslg = Join-Path $env:ProgramFiles 'WSL\wslg.exe'
if (Test-Path $wslg) {
    $wslHome = (& wsl.exe -d $Distro -e wslpath -a $env:USERPROFILE.Replace('\', '/')).Trim()
    $value = "`"$wslg`" -d $Distro -- sh -c `"tmux new-session -d -s main -c '$wslHome'; exec sleep infinity`""
    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    if ((Get-ItemProperty $run -Name 'WSL-tmux-prestart' -ErrorAction SilentlyContinue).'WSL-tmux-prestart' -eq $value) {
        'ok      logon pre-start'
    } else {
        Set-ItemProperty $run -Name 'WSL-tmux-prestart' -Value $value
        "set     logon pre-start: $value"
    }
} else {
    "note    $wslg not found (Store version of WSL needed); logon pre-start skipped"
}
