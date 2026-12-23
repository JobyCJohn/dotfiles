param(
    [string]$UserDirectory = (Join-Path $env:APPDATA 'Code\User'),
    [string]$LegacyProfile = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'),
    [string]$VSCodeProfile = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.VSCode_profile.ps1'),
    [string]$SharedProfile = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'),
    [string]$ThemePath = (Join-Path $HOME '.oh-my-posh\spaceship.omp.json'),
    [string[]]$ProjectDirectories = @($HOME)
)

$ErrorActionPreference = 'Stop'
$pwsh = (Get-Command pwsh -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$nvim = (Get-Command nvim -CommandType Application -ErrorAction Stop | Select-Object -First 1).Source
$settings = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'settings.json'))
$originalPwsh = '"pwsh.exe"'
$originalNvim = '"nvim.exe"'
if (-not $settings.Contains($originalPwsh) -or -not $settings.Contains($originalNvim)) {
    throw 'VS Code settings no longer contain the expected executable paths; update the installer.'
}
$settings = $settings.Replace($originalPwsh, ($pwsh | ConvertTo-Json -Compress))
$settings = $settings.Replace($originalNvim, ($nvim | ConvertTo-Json -Compress))
$projectAnchor = '"gitProjectManager.baseProjectsFolders": []'
if (-not $settings.Contains($projectAnchor)) { throw 'Project folders anchor not found.' }
$projectJson = ConvertTo-Json -InputObject @($ProjectDirectories) -Compress
$settings = $settings.Replace($projectAnchor, "`"gitProjectManager.baseProjectsFolders`": $projectJson")
$fontNames = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts' -ErrorAction SilentlyContinue |
    ForEach-Object { $_.PSObject.Properties.Name }
if ($fontNames -contains 'MesloLGLDZ Nerd Font Mono Regular (TrueType)') {
    $settings = $settings.Replace('MesloLGL NF', 'MesloLGLDZ Nerd Font Mono')
}
$anchor = '"powershell.enableProfileLoading": true,'
if (-not $settings.Contains($anchor)) { throw 'PowerShell settings anchor not found.' }
$extensionSettings = @"
"powershell.powerShellAdditionalExePaths": { "Dotfiles PowerShell 7": $($pwsh | ConvertTo-Json -Compress) },
  "powershell.powerShellDefaultVersion": "Dotfiles PowerShell 7",
  $anchor
"@
$settings = $settings.Replace($anchor, $extensionSettings)

New-Item -ItemType Directory -Force -Path $UserDirectory | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
foreach ($name in 'settings.json', 'keybindings.json') {
    $target = Join-Path $UserDirectory $name
    $item = Get-Item -LiteralPath $target -Force -ErrorAction SilentlyContinue
    if ($item) {
        $backup = "$target.bak-$stamp"
        Move-Item -LiteralPath $target -Destination $backup -ErrorAction Stop
        "backup  $backup"
    }
}
[IO.File]::WriteAllText((Join-Path $UserDirectory 'settings.json'), $settings, [Text.UTF8Encoding]::new($false))
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'keybindings.json') -Destination (Join-Path $UserDirectory 'keybindings.json') -Force

function Install-IfMissing([string]$Source, [string]$Target) {
    if (Get-Item -LiteralPath $Target -Force -ErrorAction SilentlyContinue) {
        if (-not (Test-Path -LiteralPath $Target -PathType Leaf)) {
            Write-Warning "Existing path left unchanged; check its target: $Target"
            return
        }
        if ((Get-FileHash -LiteralPath $Source).Hash -ne (Get-FileHash -LiteralPath $Target).Hash) {
            Write-Warning "Existing file left unchanged; check its configuration: $Target"
        }
        return
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $Target) | Out-Null
    Copy-Item -LiteralPath $Source -Destination $Target -ErrorAction Stop
    "created $Target"
}

$repo = Split-Path $PSScriptRoot
Install-IfMissing (Join-Path $repo 'terminal-pwsh\Microsoft.PowerShell_profile.ps1') $SharedProfile
Install-IfMissing (Join-Path $repo 'oh-my-posh\spaceship.omp.json') $ThemePath
if (-not (Get-Command oh-my-posh -CommandType Application -ErrorAction SilentlyContinue)) {
    Write-Warning 'oh-my-posh was not found on PATH. Install it separately to enable the prompt.'
}
Install-IfMissing (Join-Path $PSScriptRoot 'WindowsPowerShell_profile.ps1') $LegacyProfile
Install-IfMissing (Join-Path $PSScriptRoot 'Microsoft.VSCode_profile.ps1') $VSCodeProfile
"configured VS Code: $UserDirectory"
