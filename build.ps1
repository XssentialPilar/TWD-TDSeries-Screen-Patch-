param([string]$CompilerPath)
$ErrorActionPreference = 'Stop'
if (-not $CompilerPath) {
    $CompilerPath = (Get-Command x86_64-w64-mingw32-clang++.exe -ErrorAction SilentlyContinue).Source
}
if (-not $CompilerPath -or -not (Test-Path -LiteralPath $CompilerPath -PathType Leaf)) {
    throw 'Pass the path to the LLVM-MinGW x64 compiler with -CompilerPath.'
}

$outDir = Join-Path $PSScriptRoot 'dist'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$scriptPath = Join-Path $PSScriptRoot 'adaptive_ui.lua'
$source = [IO.File]::ReadAllText($scriptPath)
if ($source.Contains(')TWDUILUA"')) { throw 'Invalid Lua raw string delimiter' }
[IO.File]::WriteAllText((Join-Path $outDir 'adaptive_ui.inc'), 'R"TWDUILUA(' + $source + ')TWDUILUA"', [Text.UTF8Encoding]::new($false))
& $CompilerPath "-I$outDir" -std=c++17 -O2 -Wall -Wextra -Werror -static -shared `
    (Join-Path $PSScriptRoot 'screen_patch.cpp') -luser32 -o (Join-Path $outDir 'dinput8.dll')
if ($LASTEXITCODE -ne 0) { throw 'Screen patch build failed.' }
