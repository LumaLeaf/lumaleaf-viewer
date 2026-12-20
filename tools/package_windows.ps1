<#
.SYNOPSIS
Package a verified Windows Release build as a portable ZIP and SHA-256 checksum.

.DESCRIPTION
Copy the Flutter Release payload into a top-level versioned folder, refuse
symbol/log/local-state files, create the portable ZIP with Windows tar, and
write the matching SHA256SUMS.txt. Used locally, by CI and by the manual
release-draft workflow. This does not sign the executable or publish anything.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$PayloadDir,

    [Parameter(Mandatory = $true)]
    [string]$OutputDir,

    # Defaults to the version in the repository's pubspec.yaml.
    [string]$Version = '',

    [string]$AssetStem = 'LumaLeaf-Viewer'
)

$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($Version)) {
    $pubspec = Join-Path (Split-Path $PSScriptRoot -Parent) 'pubspec.yaml'
    $line = Select-String -LiteralPath $pubspec -Pattern '^version:\s*([^\s+#]+)' | Select-Object -First 1
    if ($null -eq $line) { throw "Could not read version from $pubspec" }
    $Version = $line.Matches[0].Groups[1].Value
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') {
    throw "Version '$Version' must be a three-part numeric version such as 0.1.0."
}
if ($AssetStem -notmatch '^[A-Za-z0-9._-]+$') {
    throw "AssetStem '$AssetStem' contains unsupported characters."
}

$payload = (Resolve-Path -LiteralPath $PayloadDir).Path
$out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDir)
if (-not (Test-Path -LiteralPath $out)) { New-Item -ItemType Directory -Force -Path $out | Out-Null }
$out = (Resolve-Path -LiteralPath $out).Path

$required = @(
    'lumaleaf_viewer.exe',
    'flutter_windows.dll',
    'data\app.so',
    'data\quirewise_image_sdk.dll',
    'data\licenses\quirewise\LICENSE',
    'data\flutter_assets\NOTICES.Z'
)
foreach ($relative in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $payload $relative) -PathType Leaf)) {
        throw "Release payload is incomplete: missing $relative under $payload"
    }
}

# A portable public archive must only contain the built application payload.
$payloadFiles = @(Get-ChildItem -LiteralPath $payload -Recurse -File)
$badFiles = @($payloadFiles | Where-Object {
    $_.Extension -in @('.pdb', '.log', '.zip', '.tmp') -or
    $_.Name -in @('preferences.json', 'state.json') -or
    $_.FullName -match '[\\/]\.agent([\\/]|$)'
})
if ($badFiles.Count -gt 0) {
    $names = ($badFiles | ForEach-Object { $_.FullName }) -join '; '
    throw "Refusing to package symbols/logs/local data/internal files: $names"
}

$folderName = "$AssetStem-v$Version-windows-x64"
$zipName = "$folderName-portable.zip"
$zipPath = Join-Path $out $zipName
$sumsPath = Join-Path $out 'SHA256SUMS.txt'
if (Test-Path -LiteralPath $zipPath -PathType Leaf) { Remove-Item -LiteralPath $zipPath -Force }

$stage = Join-Path ([IO.Path]::GetTempPath()) ("lumaleaf-viewer-package-" + [guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Force -Path $stage | Out-Null
    Copy-Item -LiteralPath $payload -Destination (Join-Path $stage $folderName) -Recurse -Force
    $tar = Get-Command tar.exe -ErrorAction SilentlyContinue
    if ($null -eq $tar) { throw 'tar.exe is required to create the portable ZIP.' }
    & $tar.Source -a -c -f $zipPath -C $stage $folderName
    if ($LASTEXITCODE -ne 0) { throw "tar.exe failed with exit code $LASTEXITCODE." }
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}

if (-not (Test-Path -LiteralPath $zipPath -PathType Leaf)) { throw 'Portable ZIP was not created.' }
$zip = Get-Item -LiteralPath $zipPath
if ($zip.Length -le 0) { throw 'Portable ZIP is empty.' }
$sha256 = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$sumLine = "$sha256  $zipName"
Set-Content -LiteralPath $sumsPath -Value $sumLine -Encoding Ascii

if ($env:GITHUB_OUTPUT) {
    $outputs = @(
        "version=$Version"
        "folder_name=$folderName"
        "zip_name=$zipName"
        "zip_path=$zipPath"
        "checksum_path=$sumsPath"
        "sha256=$sha256"
        "size_bytes=$($zip.Length)"
    )
    Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value $outputs -Encoding Utf8
}

Write-Output "Portable package: $zipPath"
Write-Output "Bytes: $($zip.Length)"
Write-Output "SHA256: $sha256"
Write-Output "Checksum file: $sumsPath"
