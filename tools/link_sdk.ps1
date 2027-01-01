# Link the verified Windows x64 SDK kit into the single DLL loaded by Viewer.
param(
  [Parameter(Mandatory)][string]$Archive,
  [Parameter(Mandatory)][string]$OutputDir
)
$ErrorActionPreference = 'Stop'
$expected = '7e14a8284fddf1797b3e2de99be1c707453689591e647206b051b61bfd65fcde'
if ((Get-FileHash -LiteralPath $Archive -Algorithm SHA256).Hash -ne $expected) {
  throw 'Expected the Quirewise Image SDK 0.5.0 Windows x64 release ZIP.'
}
$gcc = (Get-Command gcc.exe).Source
$bin = Split-Path $gcc
$lib = Join-Path (Split-Path $bin) 'lib'
$runtime = Split-Path (& $gcc -print-libgcc-file-name)
$tempRoot = (Resolve-Path -LiteralPath ([IO.Path]::GetTempPath())).Path
$kit = Join-Path $tempRoot ([guid]::NewGuid().ToString())
function Get-SdkExports([string]$Path) {
  $table = & "$bin/objdump.exe" -p $Path
  if ($LASTEXITCODE) { throw "Cannot inspect $Path" }
  foreach ($line in $table) {
    if ($line -match '\s(qwi_\w+)$') { $Matches[1] }
  }
}
try {
  Expand-Archive -LiteralPath $Archive -DestinationPath $kit
  $exports = @(Get-SdkExports "$kit/shared/bin/quirewise_image_sdk.dll")
  if ($exports.Count -ne 116) { throw 'Unexpected SDK exports.' }
  @('EXPORTS') + $exports | Set-Content "$kit/sdk.def" -Encoding ascii
  $archives = (Get-ChildItem "$kit/static/lib/*.a").FullName
  $dll = Join-Path $kit 'quirewise_image_sdk.dll'
  & "$bin/ld.exe" -shared -Bstatic --no-insert-timestamp -s -o $dll `
    "$lib/dllcrt2.o" "$runtime/crtbegin.o" "$kit/sdk.def" "-L$lib" "-L$runtime" `
    --start-group @archives -lmingw32 -lgcc -lgcc_eh -lmoldname -lmingwex `
    -lmsvcrt -lpthread -lkernel32 --end-group "$runtime/crtend.o"
  if ($LASTEXITCODE) { throw 'Linking the SDK failed.' }
  if (Compare-Object $exports @(Get-SdkExports $dll)) { throw 'SDK export mismatch.' }
  $imports = & "$bin/objdump.exe" -p $dll | ForEach-Object {
    if ($_ -match 'DLL Name: (\S+)') { $Matches[1] }
  }
  if ($LASTEXITCODE -or (Compare-Object @('KERNEL32.dll', 'msvcrt.dll') @($imports))) {
    throw 'The linked SDK must depend only on KERNEL32.dll and msvcrt.dll.'
  }
  New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null
  Copy-Item -LiteralPath $dll -Destination $OutputDir -Force
  Get-FileHash -LiteralPath (Join-Path $OutputDir 'quirewise_image_sdk.dll')
} finally {
  if ((Test-Path -LiteralPath $kit) -and
      (Resolve-Path -LiteralPath $kit).Path -eq $kit -and
      (Split-Path -Parent $kit) -eq $tempRoot.TrimEnd('\')) {
    Remove-Item -LiteralPath $kit -Recurse -Force
  }
}
