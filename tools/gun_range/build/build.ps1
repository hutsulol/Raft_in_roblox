param(
    [string]$Ref = 'E:\Roblox-output\Astra-night-20261227\ref\guns',
    [string]$Blender = 'C:\Program Files\Blender Foundation\Blender 4.5\blender.exe'
)
$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..\..\..')
try {
    & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/gun_range/build/convert.py -- $Ref
    if ($LASTEXITCODE) { throw 'Mesh conversion failed' }
    & (Join-Path (Split-Path -Parent $Blender) '4.5\python\bin\python.exe') tools/gun_range/build/ui.py
    if ($LASTEXITCODE) { throw 'UI build failed' }
    & ./bin/lune.exe run tools/gun_range/build/pack.luau
    if ($LASTEXITCODE) { throw 'Place build failed' }
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Install.ps1') -Destination out/gun_range/Install.ps1 -Force
    & ./bin/lune.exe run tests/defense_range.luau
    if ($LASTEXITCODE) { throw 'Gun range check failed' }
} finally {
    Pop-Location
}
