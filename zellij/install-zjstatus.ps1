$ErrorActionPreference = 'Stop'
$version = '0.25.0'
$sha256 = '282ceab219e56e1908c9fac33907241fe6c3e1ef7d85faab3e5f438cef87b8fe'
$directory = Join-Path $HOME '.local\share\zellij\plugins'
$destination = Join-Path $directory "zjstatus-v$version.wasm"

if (Test-Path -LiteralPath $destination) {
    if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $sha256) {
        throw "Existing plugin has an unexpected checksum; inspect it before removing: $destination"
    }
    Write-Output "ok      $destination"
    return
}

New-Item -ItemType Directory -Force -Path $directory | Out-Null
$temporary = Join-Path $directory ([System.IO.Path]::GetRandomFileName())
try {
    $url = "https://github.com/dj95/zjstatus/releases/download/v$version/zjstatus.wasm"
    Invoke-WebRequest -Uri $url -OutFile $temporary
    if ((Get-FileHash -LiteralPath $temporary -Algorithm SHA256).Hash -ne $sha256) {
        throw 'Downloaded zjstatus checksum does not match the pinned release.'
    }
    Move-Item -LiteralPath $temporary -Destination $destination -ErrorAction Stop
    Write-Output "installed $destination"
} finally {
    if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
}