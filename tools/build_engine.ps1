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
  'quirewise-image-sdk' = '9fca67619174ed94f624aad463fa885c9d9cd879'
  'quirewise-image'     = '65e11a4e754a86e58dd9e202c06c789a1f2da366'
  'quirewise-pixel'     = '572794d86df03cb363a5341090468a2329de6402'
  'quirewise-ir'        = '7d16b1da12b2d6447624787eef590e53a4c90a1d'
  'quirewise-core'      = '232e725797d0fdc0d810b8c09fb674855014ba51'
  'quirewise-types'     = '380fe81511b4aad8e77e5c7d6029c181fa32c3a6'
  'quirewise-deflate'   = '53abba8e0a78ddf522d8b591f72ffc6e26ebab71'
  'quirewise-lzma'      = '40b2fead02b48cc5b50c37073c58b2f6f15a18c5'
  'quirewise-ccitt'     = '1beac9862ef47df238d4ac79b6a9610036357fb1'
  'quirewise-bzip2'     = 'cac872bd7b1e982efea889b930c40acd9d45b10b'
  'quirewise-png'       = '7a8d513f80557603cf3e8530e37f603a9aeac025'
  'quirewise-jpeg'      = '1aa43574c968a9a89c46f073d5398a9dae0a625c'
  'quirewise-jp2'       = '7d34e8552bcc17deb0c9ecfade8ac631db3e7f4e'
  'quirewise-tiff'      = '36b6b8e15773e4cf1336db43f18aafacd61d408d'
  'quirewise-webp'      = 'c81d51dd1c76c5a907baeef3023af45cfccdde1f'
  'quirewise-jxl'       = '741ff934aa109d04056ea4f015b9cc02b695573b'
  'quirewise-av1'       = 'fae12ff8716797de5b024bcd715b3dabef49ab73'
  'quirewise-hevc'      = '97faf627edc9cd47e96421f4ead6c30275267f8d'
  'quirewise-heif'      = '7882eb361d8f95ab430b6c13d1a6fed3d6845c0c'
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
