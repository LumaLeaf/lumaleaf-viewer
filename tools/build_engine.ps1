# Rebuilds third_party/quirewise/quirewise_image_sdk.dll from pinned upstream
# Quirewise commits on Windows x64 with MinGW-w64 GCC, CMake and Ninja.
# The application build never runs this script; it ships the verified DLL.
param(
  [string]$WorkDir = (Join-Path $env:TEMP 'lumaleaf-viewer-engine-build'),
  [string]$OutputDir = '',
  [int]$Jobs = 6,
  [switch]$Force
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not $OutputDir) { $OutputDir = Join-Path $Root 'third_party\quirewise' }

# Keep these revisions aligned with third_party/quirewise/UPSTREAM.md.
$Pins = [ordered]@{
  'quirewise-image-sdk' = 'b34905d94a5a38f36429516c8a6f565f62548381'
  'quirewise-image'     = 'a6347592f4a5be14c5e089dfc5fe14c188eccce9'
  'quirewise-pixel'     = '274942c3ab05286fa34221a8edb858bc4926be64'
  'quirewise-ir'        = 'b78748641a7a33cbb0f5fff334f1e35a8b4ac0e8'
  'quirewise-core'      = '8c26df73182608c0a1e4e1cf36b75c4819587a27'
  'quirewise-types'     = '1fd6726668754c5a03e19951185e716d090515b3'
  'quirewise-deflate'   = '711ac74311866914bbfe80c667f421b30d36fc0c'
  'quirewise-lzma'      = '6d30198d0d6ef0b09c6a2ba1737c71b3a88035ee'
  'quirewise-ccitt'     = 'a25deed2dd5d49a154c0942189903a04f174b924'
  'quirewise-bzip2'     = '59a8f22baeabee1391f3284d36cf09a44d2c2ec8'
  'quirewise-png'       = 'fe50792b04ae8328ea3763b3ceaff9db87a3e87f'
  'quirewise-jpeg'      = '28c40817f139e55fffbaa07276955b82a4ffe13b'
  'quirewise-jp2'       = '220e2027cda1aeb3881426b8589644ee28095d02'
  'quirewise-tiff'      = '6644d704968cd304ca4285177e8c009846a8af2c'
  'quirewise-webp'      = '6c8610cc0d168d83449285807c518b726917316b'
  'quirewise-jxl'       = '275c23174d788eb7af81e020b6efca4dbef49166'
  'quirewise-av1'       = 'a8aa9709cbc240e3db41f1b8f69bcdeb378a119d'
  'quirewise-hevc'      = 'db93472a762d7b093832b3555a1fe4857c72b8b4'
  'quirewise-heif'      = '47370dbe1733620dabb00cda9144ad5e95a6a5e8'
}

foreach ($tool in 'git', 'cmake', 'ninja') {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
    throw "Required build tool not found on PATH: $tool"
  }
}
$Gcc = (Get-Command gcc -ErrorAction SilentlyContinue).Source
if (-not $Gcc -and (Test-Path 'C:\msys64\mingw64\bin\gcc.exe')) {
  $env:PATH = "C:\msys64\mingw64\bin;$env:PATH"
  $Gcc = 'C:\msys64\mingw64\bin\gcc.exe'
}
if (-not $Gcc) { throw 'MinGW-w64 gcc was not found. Install MSYS2 mingw-w64-gcc or put gcc on PATH.' }
$Gxx = Join-Path (Split-Path $Gcc -Parent) 'g++.exe'
if (-not (Test-Path $Gxx)) { throw "MinGW-w64 g++ was not found next to $Gcc" }
$GccF = $Gcc.Replace('\', '/')
$GxxF = $Gxx.Replace('\', '/')

function Convert-ToFwd([string]$Path) { return $Path.Replace('\', '/') }

function Invoke-Checked([string]$Exe, [string[]]$Arguments) {
  & $Exe @Arguments
  if ($LASTEXITCODE -ne 0) { throw "$Exe failed with exit code $LASTEXITCODE" }
}

$Sources = Join-Path $WorkDir 'sources'
$Prefix = Convert-ToFwd (Join-Path $WorkDir 'prefix')
$SdkBuild = Convert-ToFwd (Join-Path $WorkDir 'sdk-build')
$SdkInstall = Convert-ToFwd (Join-Path $WorkDir 'sdk-install')
New-Item -ItemType Directory -Force -Path $Sources, (Join-Path $WorkDir 'prefix') | Out-Null

foreach ($repo in $Pins.Keys) {
  $pin = $Pins[$repo]
  $dest = Join-Path $Sources $repo
  if (Test-Path (Join-Path $dest '.git')) {
    $head = (& git -C $dest rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $head -ne $pin) {
      throw "Existing checkout $dest is not at pinned revision $pin (found $head). Use an empty WorkDir or restore it."
    }
    continue
  }
  Write-Output "Fetching $repo @ $pin"
  New-Item -ItemType Directory -Force -Path $dest | Out-Null
  Invoke-Checked git @('-C', $dest, 'init', '-q')
  Invoke-Checked git @('-C', $dest, 'remote', 'add', 'origin', "https://github.com/Quirewise/$repo.git")
  Invoke-Checked git @('-C', $dest, 'fetch', '--depth', '1', '--no-tags', 'origin', $pin)
  Invoke-Checked git @('-C', $dest, 'checkout', '-q', '--detach', $pin)
}

# HEIF and its AV1 / HEVC providers are consumed as installed CMake packages.
foreach ($dep in 'av1', 'hevc', 'heif') {
  $src = Convert-ToFwd (Join-Path $Sources "quirewise-$dep")
  $build = Convert-ToFwd (Join-Path $WorkDir "build-$dep")
  Write-Output "=== $dep ==="
  Invoke-Checked cmake @(
    '-S', $src, '-B', $build, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
    "-DCMAKE_C_COMPILER=$GccF", "-DCMAKE_CXX_COMPILER=$GxxF",
    '-DBUILD_TESTING=OFF', "-DCMAKE_PREFIX_PATH=$Prefix", "-DCMAKE_INSTALL_PREFIX=$Prefix"
  )
  Invoke-Checked cmake @('--build', $build, '--parallel', "$Jobs")
  Invoke-Checked cmake @('--install', $build)
}

$sdkSrc = Convert-ToFwd (Join-Path $Sources 'quirewise-image-sdk')
$configureArgs = @(
  '-S', $sdkSrc, '-B', $SdkBuild, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
  "-DCMAKE_C_COMPILER=$GccF", "-DCMAKE_CXX_COMPILER=$GxxF",
  "-DCMAKE_PREFIX_PATH=$Prefix", "-DCMAKE_INSTALL_PREFIX=$SdkInstall",
  '-DQUIREWISE_IMAGE_SDK_BUILD_SHARED=ON',
  '-DQUIREWISE_IMAGE_SDK_BUILD_TESTS=OFF',
  '-DQUIREWISE_IMAGE_SDK_BUILD_EXAMPLES=OFF',
  '-DQUIREWISE_IMAGE_SDK_WERROR=OFF',
  '-DBUILD_TESTING=OFF'
)
foreach ($dep in 'image', 'pixel', 'ir', 'core', 'types', 'deflate', 'lzma', 'ccitt', 'bzip2', 'png', 'jpeg', 'jp2', 'tiff', 'webp', 'jxl') {
  $var = $dep.ToUpperInvariant()
  $path = Convert-ToFwd (Join-Path $Sources "quirewise-$dep")
  $configureArgs += "-DQUIREWISE_${var}_SOURCE_DIR=$path"
}
Write-Output '=== quirewise-image-sdk ==='
Invoke-Checked cmake $configureArgs
Invoke-Checked cmake @('--build', $SdkBuild, '--target', 'quirewise_image_sdk', '--parallel', "$Jobs")
Invoke-Checked cmake @('--install', $SdkBuild)

$builtDll = Join-Path $WorkDir 'sdk-install\bin\quirewise_image_sdk.dll'
if (-not (Test-Path $builtDll)) { throw "Expected DLL was not installed: $builtDll" }
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
$target = Join-Path $OutputDir 'quirewise_image_sdk.dll'
Copy-Item $builtDll $target -Force
$hash = (Get-FileHash $target -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output "Installed $target"
Write-Output "SHA-256 $hash"
