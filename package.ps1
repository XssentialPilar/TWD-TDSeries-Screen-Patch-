param(
    [Parameter(Mandatory)]
    [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')]
    [string]$Version,
    [string]$CompilerPath
)

$ErrorActionPreference = 'Stop'
& (Join-Path $PSScriptRoot 'build.ps1') -CompilerPath $CompilerPath

$outDir = Join-Path $PSScriptRoot "release/v$Version"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$zipName = "TWD-Definitive-Screen-Patch-v$Version-win-x64.zip"
$zipPath = Join-Path $outDir $zipName
$files = @(
    (Join-Path $PSScriptRoot 'dist/dinput8.dll')
    (Join-Path $PSScriptRoot 'README.md')
    (Join-Path $PSScriptRoot 'CHANGELOG.md')
)
Compress-Archive -LiteralPath $files -DestinationPath $zipPath -CompressionLevel Optimal -Force

$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$checksumPath = Join-Path $outDir 'SHA256SUMS.txt'
Set-Content -LiteralPath $checksumPath -Value "$hash  $zipName" -Encoding Ascii
Get-Item -LiteralPath $zipPath, $checksumPath
