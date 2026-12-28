param([switch]$InstallOnly)
$ErrorActionPreference = 'Stop'
$studio = (Get-Process -Name RobloxStudioBeta -ErrorAction SilentlyContinue |
    Where-Object { $_.Path } | Select-Object -First 1).Path
if (-not $studio) {
    $studio = (Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions\*\RobloxStudioBeta.exe" -File |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1).FullName
}
if (-not $studio) { throw 'Roblox Studio not found.' }
$content = Join-Path (Split-Path -Parent $studio) 'content'
if (-not (Test-Path -LiteralPath $content -PathType Container)) { throw 'Studio content missing.' }
$source = Join-Path $PSScriptRoot 'content\RaftGunsLocal'
$dest = Join-Path $content 'RaftGunsLocal'
$files = @(Get-ChildItem -LiteralPath $source -Recurse -File | Where-Object { $_.Extension -in @('.mesh','.png') })
if ($files.Count -ne 117) { throw "Incomplete package ($($files.Count) files)." }
foreach ($file in $files) {
    $to = Join-Path $dest $file.FullName.Substring($source.Length+1)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $to) | Out-Null
    if ((Test-Path -LiteralPath $to) -and (Get-FileHash -LiteralPath $to).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) { continue }
    Copy-Item -LiteralPath $file.FullName -Destination $to -Force
}
Write-Output "Installed locally in $dest"
if (-not $InstallOnly) {
    $scene = Join-Path $PSScriptRoot 'GunRange.rbxlx'
    Start-Process -FilePath $studio -ArgumentList ('"'+$scene+'"') -WindowStyle Normal
}
