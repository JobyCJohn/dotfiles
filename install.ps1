<#
Links the terminal setup in this repo into place:
  Alacritty -> launch-tmux.cmd -> tmux in the configured WSL distribution (session "main").
  The native Windows Zellij configuration remains available separately.
  - %APPDATA%\alacritty\*  (each file)       -> alacritty\
  - %APPDATA%\Zellij\config (folder)         -> zellij\  (config.kdl, keybinds\tmux.kdl)
  - ~\.wezterm.lua                          -> .config\wezterm\.wezterm.lua
  - ~\.wezterm\dotfiles                    -> .config\wezterm\ (WezTerm modules)
  - Documents\PowerShell\<profile>           -> terminal-pwsh\Microsoft.PowerShell_profile.ps1
  - ~\.oh-my-posh\spaceship.omp.json        -> oh-my-posh\  (prompt; sets the tab title to the folder)
  - oh-my-posh.exe from the GitHub release, not the winget MSIX (oh-my-posh\install-omp.ps1; re-run to update)
  - WSL (via wsl\install.sh, asks for sudo): tmux + zsh + oh-my-posh + nvim, ~/.tmux.conf -> tmux\.tmux.conf,
    ~/.zshrc -> wsl\zshrc,
    ~/.config/nvim -> the Windows nvim config; see the header of wsl\install.sh
  - HKCU Run "WSL-tmux-prestart" is removed: WSL and tmux start when Alacritty opens
nvim is not handled here (separate repo).

Needs Developer Mode (symlinks without admin) or an elevated shell, and PowerShell 7.
WSL setup is skipped if the selected distribution is unavailable or -SkipWSL is used.
Existing files are renamed to *.bak-<timestamp>, never deleted. Safe to re-run.
#>
param(
    [string]$Distro = 'Ubuntu',
    [string]$DotfilesRoot = $(if ($env:DOTFILES_ROOT) { $env:DOTFILES_ROOT } else { $PSScriptRoot }),
    [switch]$WezTermOnly,
    [switch]$SkipWSL,
    [switch]$RemoveOmpMsix
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath $DotfilesRoot -ErrorAction Stop).ProviderPath
if (-not (Test-Path -LiteralPath (Join-Path $repo 'terminal-pwsh\Microsoft.PowerShell_profile.ps1') -PathType Leaf)) {
    throw "Not a dotfiles checkout: $repo"
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

$devMode = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -ErrorAction SilentlyContinue).AllowDevelopmentWithoutDevLicense -eq 1
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
if (-not ($devMode -or $isAdmin)) { throw 'Creating symlinks needs Developer Mode (Settings > System > For developers) or an elevated shell.' }

. (Join-Path $repo 'scripts\install-helpers.ps1')

function Add-UserPathEntry($Key, [string]$Entry, [string]$ResolvedEntry) {
    $raw = [string]$Key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    foreach ($item in $raw -split ';') {
        $expanded = [Environment]::ExpandEnvironmentVariables($item.Trim().Trim('"')).TrimEnd('\')
        if ($expanded -and $expanded -ieq $ResolvedEntry.TrimEnd('\')) { return $false }
    }

    $kind = if ($Key.GetValueNames() -contains 'Path') {
        $Key.GetValueKind('Path')
    } else {
        [Microsoft.Win32.RegistryValueKind]::ExpandString
    }
    if ($kind -notin @([Microsoft.Win32.RegistryValueKind]::String, [Microsoft.Win32.RegistryValueKind]::ExpandString)) {
        throw 'The Windows user PATH has an unsupported registry type.'
    }
    # Do not change the meaning of literal percent signs in an existing REG_SZ.
    if ($kind -eq [Microsoft.Win32.RegistryValueKind]::String -and $raw.Contains('%')) {
        $Entry = $ResolvedEntry
    } else {
        $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
    }
    $updated = if ($raw) { $raw.TrimEnd(';') + ';' + $Entry } else { $Entry }
    $Key.SetValue('Path', $updated, $kind)
    return $true
}

function Send-EnvironmentChanged {
    if (-not ('Dotfiles.EnvironmentNotification' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Dotfiles {
    public static class EnvironmentNotification {
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr SendMessageTimeout(IntPtr window, uint message, UIntPtr wParam,
            string lParam, uint flags, uint timeout, out UIntPtr result);
    }
}
'@
    }
    $result = [UIntPtr]::Zero
    [void][Dotfiles.EnvironmentNotification]::SendMessageTimeout(
        [IntPtr]0xffff, 0x001a, [UIntPtr]::Zero, 'Environment', 2, 1000, [ref]$result
    )
}

function Set-SharedTerminalLinks {
    Set-Link (Join-Path $HOME '.wezterm\dotfiles') (Join-Path $repo '.config\wezterm')
    Set-Link (Join-Path $HOME '.wezterm.lua') (Join-Path $repo '.config\wezterm\.wezterm.lua')
    Set-Link $profilePath (Join-Path $repo 'terminal-pwsh\Microsoft.PowerShell_profile.ps1')
    Set-Link (Join-Path $HOME '.oh-my-posh\spaceship.omp.json') (Join-Path $repo 'oh-my-posh\spaceship.omp.json')
}

$profilePath = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
Set-ManagedConfigLink (Join-Path $env:LOCALAPPDATA 'lazygit\config.yml') (Join-Path $repo '.config\lazygit\config.yml')
Set-ManagedConfigLink (Join-Path $env:APPDATA 'bat\config') (Join-Path $repo '.config\bat\config')
if ($WezTermOnly) {
    Set-SharedTerminalLinks
    if (-not (Get-Command oh-my-posh -CommandType Application -ErrorAction SilentlyContinue)) {
        Write-Warning 'oh-my-posh was not found on PATH. Install it separately to enable the prompt.'
    }
    return
}

# Per file, not the folder: a running Alacritty locks %APPDATA%\alacritty. Re-run after adding files.
$alacritty = Join-Path $repo 'alacritty'
Get-ChildItem $alacritty -Recurse -File | ForEach-Object {
    Set-Link (Join-Path $env:APPDATA ('alacritty' + $_.FullName.Substring($alacritty.Length))) $_.FullName
}
# Whole folder, so whatever Zellij writes there (settings screen, new keybind presets) lands in the repo.
& (Join-Path $repo 'zellij\install-zjstatus.ps1')
Set-Link (Join-Path $env:APPDATA 'Zellij\config') (Join-Path $repo 'zellij')
$zellijPath = Join-Path $env:APPDATA 'Zellij\config'
$environmentKey = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment', $true)
if (-not $environmentKey) { throw 'Cannot open the Windows user environment registry key.' }
try {
    $pathChanged = Add-UserPathEntry $environmentKey '%APPDATA%\Zellij\config' $zellijPath
} finally {
    $environmentKey.Dispose()
}
if ($pathChanged) {
    try { Send-EnvironmentChanged } catch { Write-Warning "User PATH changed, but notification failed: $_" }
    "added   Zellij config to user PATH"
}
if (($env:Path -split ';' | Where-Object { $_.TrimEnd('\') -ieq $zellijPath.TrimEnd('\') }).Count -eq 0) {
    $env:Path = "$zellijPath;$env:Path"
}
Set-SharedTerminalLinks
& (Join-Path $repo 'oh-my-posh\install-omp.ps1') -RemoveMsix:$RemoveOmpMsix

if (-not $SkipWSL) {
    $wsl = Get-Command wsl.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $wslRepo = if ($wsl) {
        (& $wsl.Source -d $Distro -e wslpath -a $repo.Replace('\', '/') 2>$null | Out-String).Trim()
    }
    if (-not $wsl -or $LASTEXITCODE -ne 0 -or -not $wslRepo) {
        Write-Warning "WSL distro '$Distro' is unavailable; skipping WSL setup."
    } else {
        $cmdPath = (Join-Path $env:SystemRoot 'System32\cmd.exe').Replace('\', '/')
        $wslCmd = (& $wsl.Source -d $Distro -e wslpath -a $cmdPath | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or -not $wslCmd) { throw 'Cannot resolve cmd.exe inside WSL.' }
        & $wsl.Source -d $Distro -e env "WINDOWS_CMD=$wslCmd" bash "$wslRepo/wsl/install.sh" $stamp
        if ($LASTEXITCODE -ne 0) { throw 'wsl/install.sh failed.' }
        if ([Environment]::GetEnvironmentVariable('DOTFILES_WSL_DISTRO', 'User') -cne $Distro) {
            [Environment]::SetEnvironmentVariable('DOTFILES_WSL_DISTRO', $Distro, 'User')
            try { Send-EnvironmentChanged } catch { Write-Warning "WSL distro changed, but notification failed: $_" }
        }
        $env:DOTFILES_WSL_DISTRO = $Distro
    }
} else {
    'skipped WSL setup'
}

# Start WSL and tmux on demand instead of at logon.
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
if (Get-ItemProperty $run -Name 'WSL-tmux-prestart' -ErrorAction SilentlyContinue) {
    Remove-ItemProperty $run -Name 'WSL-tmux-prestart'
    'removed logon pre-start'
} else {
    'ok      no logon pre-start'
}
