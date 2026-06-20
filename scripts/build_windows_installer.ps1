# Builds Release Windows desktop app and compiles the Inno Setup installer.
# Prerequisite: Inno Setup 6 (https://jrsoftware.org/isdl.php)
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

Write-Host ">> flutter pub get" -ForegroundColor Cyan
flutter pub get

Write-Host ">> flutter build windows --release" -ForegroundColor Cyan
flutter build windows --release

$releaseCandidates = @(
    (Join-Path $root "build\windows\arm64\runner\Release"),
    (Join-Path $root "build\windows\x64\runner\Release")
)
$releaseDir = $null
foreach ($c in $releaseCandidates) {
    $t = $c.TrimEnd([char[]]@('\', '/'))
    if (Test-Path (Join-Path $t "go_fare.exe")) {
        $releaseDir = $t
        break
    }
}
if (-not $releaseDir) {
    Write-Error "go_fare.exe not found. Run ``flutter build windows --release`` first. Checked: $($releaseCandidates -join ', ')"
}

$iscc = $null
foreach ($c in @(
        "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
        "${env:ProgramFiles}\Inno Setup 6\ISCC.exe"
    )) {
    if (Test-Path $c) { $iscc = $c; break }
}
if (-not $iscc) {
    $cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($cmd) { $iscc = $cmd.Source }
}

if (-not $iscc) {
    Write-Error "ISCC.exe not found. Install Inno Setup 6, then re-run this script."
}

$iss = Join-Path $root "installer\GoFareSetup.iss"
# ISCC /D: use forward slashes so PowerShell does not treat \f in D:\flutter... as an escape.
# Never end the path with \ before a closing " — that escapes the quote and breaks the define.
$releaseForIscc = ($releaseDir -replace '\\', '/')
$defineArg = if ($releaseForIscc.Contains(' ')) {
    '/DMyAppSource="' + $releaseForIscc + '"'
} else {
    '/DMyAppSource=' + $releaseForIscc
}
Write-Host ">> `"$iscc`" $defineArg `"$iss`"" -ForegroundColor Cyan
& $iscc $defineArg $iss

$dist = Join-Path $root "installer\dist"
Write-Host "Done. Installer output: $dist" -ForegroundColor Green
