function Set-Link([string]$Path, [string]$Target) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if ($item -and $item.LinkType -in @('SymbolicLink', 'Junction') -and $item.Target -eq $Target) { "ok      $Path"; return }
    if ($item) {
        Rename-Item -LiteralPath $Path -NewName "$($item.Name).bak-$stamp"
        "backup  $Path -> $($item.Name).bak-$stamp"
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    New-Item -ItemType SymbolicLink -Path $Path -Target $Target | Out-Null
    "linked  $Path -> $Target"
}

function Set-ManagedConfigLink([string]$Path, [string]$Target) {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $item) {
        Set-Link $Path $Target
        return
    }
    if ($item.LinkType -eq 'SymbolicLink' -and $item.Target -eq $Target) {
        "ok      $Path"
        return
    }
    if (-not $item.LinkType -and -not $item.PSIsContainer) {
        try {
            $matching = (Get-FileHash -LiteralPath $Path -ErrorAction Stop).Hash -eq
                (Get-FileHash -LiteralPath $Target -ErrorAction Stop).Hash
        } catch {
            Write-Warning "Could not compare existing configuration: $Path"
            return
        }
        if ($matching) {
            Set-Link $Path $Target
            return
        }
    }
    Write-Warning "Existing configuration left unchanged: $Path"
}
