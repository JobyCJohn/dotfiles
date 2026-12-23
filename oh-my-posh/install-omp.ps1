<#
Installs or updates oh-my-posh as a plain exe from the GitHub release.
winget only ships the MSIX package, and starting it through its WindowsApps alias
costs ~50 ms more on every prompt (79 vs 28 ms per start, measured).
  - %LOCALAPPDATA%\Programs\oh-my-posh\bin\oh-my-posh.exe, on the user PATH
  - the download must match the release's checksums.txt
  - the MSIX package is retained unless -RemoveMsix is specified
Re-run to update. -Version pins a release (e.g. 33.4.2); default is the latest.
#>
param([string]$Version, [switch]$RemoveMsix)
$ErrorActionPreference = 'Stop'
$bin = Join-Path $env:LOCALAPPDATA 'Programs\oh-my-posh\bin'
$exe = Join-Path $bin 'oh-my-posh.exe'
$asset = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'posh-windows-arm64.exe' } else { 'posh-windows-amd64.exe' }

if (-not $Version) {
    $Version = (Invoke-RestMethod 'https://api.github.com/repos/JanDeDobbeleer/oh-my-posh/releases/latest').tag_name.TrimStart('v')
}
$current = if (Test-Path -LiteralPath $exe) { "$(& $exe version)".Trim() }

if ($current -eq $Version) {
    "ok      oh-my-posh $Version"
} else {
    $base = "https://github.com/JanDeDobbeleer/oh-my-posh/releases/download/v$Version"
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "omp-$PID"
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        Invoke-WebRequest "$base/$asset" -OutFile "$tmp\$asset"
        Invoke-WebRequest "$base/checksums.txt" -OutFile "$tmp\checksums.txt"
        $expected = Get-Content "$tmp\checksums.txt" |
            Where-Object { ($_ -split '\s+')[-1].TrimStart('*') -eq $asset } |
            ForEach-Object { ($_ -split '\s+')[0] }
        $actual = (Get-FileHash "$tmp\$asset" -Algorithm SHA256).Hash
        if (-not $expected -or $actual -ne $expected) { throw "SHA256 mismatch for $asset $Version (expected '$expected', got '$actual')." }
        New-Item -ItemType Directory -Force $bin | Out-Null
        Move-Item "$tmp\$asset" $exe -Force
    } finally {
        Remove-Item $tmp -Recurse -Force -ErrorAction Ignore
    }
    "installed oh-my-posh $Version (was: $(if ($current) { $current } else { 'none' })) -> $exe"
}

# Read the raw value so %VAR% entries are not expanded; SetEnvironmentVariable notifies Explorer,
# so programs started afterwards (Alacritty) see the new PATH.
$raw = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment').GetValue('Path', '', 'DoNotExpandEnvironmentNames')
if (($raw -split ';') -notcontains $bin) {
    [Environment]::SetEnvironmentVariable('Path', ($raw.TrimEnd(';') + ";$bin"), 'User')
    "added   $bin to user PATH"
}
if (($env:Path -split ';') -notcontains $bin) { $env:Path = "$bin;$env:Path" }

if ($RemoveMsix) {
    $pkg = Get-AppxPackage -Name ohmyposh.cli
    if ($pkg) {
        Remove-AppxPackage -Package $pkg.PackageFullName
        "removed MSIX $($pkg.PackageFullName)"
    }
}
