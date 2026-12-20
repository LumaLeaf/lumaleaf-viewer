[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^v?(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')]
    [string]$Version,

    [Parameter(Mandatory)]
    [string]$SourceDir,

    [Parameter(Mandatory)]
    [string]$OutputDir,

    [switch]$TestBuild,

    [ValidatePattern('^[A-Za-z0-9._-]+$')]
    [string]$TestAppId,

    [ValidatePattern('^[A-Za-z0-9._-]+$')]
    [string]$TestTag
)

[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = (Resolve-Path -LiteralPath "$PSScriptRoot/../..").Path
$source = (Resolve-Path -LiteralPath $SourceDir).Path
$target = (New-Item -ItemType Directory -Path $OutputDir -Force).FullName
$tools = (New-Item -ItemType Directory -Path "$root/build/installer-tools" -Force).FullName
$number = $Version -replace '^v', ''
$exe = Join-Path $source 'lumaleaf_viewer.exe'

foreach ($file in @(
    'lumaleaf_viewer.exe',
    'flutter_windows.dll',
    'data/app.so',
    'data/icudtl.dat',
    'data/flutter_assets/AssetManifest.bin',
    'data/flutter_assets/NOTICES.Z',
    'data/quirewise_image_sdk.dll',
    'data/licenses/quirewise/LICENSE'
)) {
    if (-not (Test-Path -LiteralPath (Join-Path $source $file) -PathType Leaf)) {
        throw "Incomplete release directory. Missing $file"
    }
}
if ((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion -ne $number) {
    throw "The Viewer executable's ProductVersion must match $number. Rebuild Flutter first."
}

function Get-VerifiedDownload([string]$Url, [string]$File, [string]$Digest) {
    $existing = Test-Path -LiteralPath $File -PathType Leaf
    if ($existing -and (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -eq $Digest) { return }
    Invoke-WebRequest -Uri $Url -OutFile $File -UseBasicParsing
    if ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -ne $Digest) {
        throw "SHA-256 mismatch for $File"
    }
}

# Keep the pinned compiler portable under build, without shortcuts or a system install.
$compiler = "$tools/inno6/ISCC.exe"
if (-not (Test-Path -LiteralPath $compiler) -or
    (Get-FileHash -LiteralPath $compiler -Algorithm SHA256).Hash -ne 'f02fa0e5f237b47d7ed1edae9b991866ec94fe02af61eb6a73e94f92fe8e0604') {
    $bootstrap = "$tools/innosetup-6.7.4.exe"
    Get-VerifiedDownload 'https://github.com/jrsoftware/issrc/releases/download/is-6_7_4/innosetup-6.7.4.exe' `
        $bootstrap 'a549929319f9120716677c685535ca4671e4b937b5fdc87e2585f32d8eb30e8c'
    $signature = Get-AuthenticodeSignature -LiteralPath $bootstrap
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notlike 'CN=Pyrsys B.V.,*') {
        throw 'Inno Setup publisher verification failed.'
    }
    $arguments = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER',
        '/PORTABLE=1', '/NOICONS', '/TASKS=""', "/DIR=`"$tools\inno6`"")
    $process = Start-Process -FilePath $bootstrap -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    if ($process.ExitCode -ne 0) { throw "Inno Setup bootstrap failed ($($process.ExitCode))." }
}

$language = "$tools/ChineseSimplified.isl"
Get-VerifiedDownload 'https://raw.githubusercontent.com/jrsoftware/issrc/is-6_7_4/Files/Languages/Unofficial/ChineseSimplified.isl' `
    $language '7d544b9bb1d142cfa11f2e5d3cc8abe2e55f8e066c5124e3772675aa236e1278'

$baseName = "LumaLeaf-Viewer-v$number-windows-x64-setup"
$defines = @("/DViewerVersion=$number", "/DReleaseDir=$source", "/DChineseMessages=$language")
if ($TestBuild) {
    $defines += '/DIsolatedTest=1'
    if ($TestAppId) { $defines += "/DTestAppId=$TestAppId" }
    if ($TestTag) {
        $baseName += "-isolated-test-$TestTag"
    } else {
        $baseName += '-isolated-test'
    }
} elseif ($TestAppId -or $TestTag) {
    throw 'TestAppId and TestTag are only valid with TestBuild.'
}

& $compiler '/Q' @defines "/O$target" "/F$baseName" "$PSScriptRoot/viewer.iss"
if ($LASTEXITCODE -ne 0) { throw "ISCC failed ($LASTEXITCODE)." }
$result = Get-Item -LiteralPath "$target/$baseName.exe"
Write-Output "Built $($result.FullName) ($($result.Length) bytes)"
