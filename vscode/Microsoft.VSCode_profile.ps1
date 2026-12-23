$sharedProfile = Join-Path $PSScriptRoot 'Microsoft.PowerShell_profile.ps1'
if (Test-Path -LiteralPath $sharedProfile -PathType Leaf) {
    . $sharedProfile
} else {
    Write-Warning "PowerShell profile not found: $sharedProfile"
}
