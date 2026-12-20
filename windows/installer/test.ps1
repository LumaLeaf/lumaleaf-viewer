[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OldSourceDir,
    [Parameter(Mandatory)][string]$NewSourceDir
)

[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# No publication artifacts are executed here. Build two isolated installers with
# their own AppId, shortcuts, associations and application launch disabled.
$old = (Resolve-Path -LiteralPath $OldSourceDir).Path
$new = (Resolve-Path -LiteralPath $NewSourceDir).Path
$oldVersion = (Get-Item -LiteralPath "$old/lumaleaf_viewer.exe").VersionInfo.ProductVersion
$newVersion = (Get-Item -LiteralPath "$new/lumaleaf_viewer.exe").VersionInfo.ProductVersion
if ([version]$oldVersion -ge [version]$newVersion) { throw 'Expected two ascending Viewer versions.' }
$workspace = (New-Item -ItemType Directory -Path "$PSScriptRoot/../../build/installer-qa/Run $([guid]::NewGuid())" -Force).FullName
$app = Join-Path $workspace 'Viewer Test'
$silent = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART')

function New-TestSetup([string]$Source, [string]$Version) {
    & "$PSScriptRoot/build.ps1" -SourceDir $Source -Version $Version -OutputDir $workspace -TestBuild | Out-Host
    return (Get-Item -LiteralPath "$workspace/LumaLeaf-Viewer-v$Version-windows-x64-setup-isolated-test.exe").FullName
}

function Invoke-TestSetup([string]$Setup, [string]$Step, [int]$Expected = 0) {
    $log = Join-Path $workspace "$Step.log"
    $arguments = $silent + @('/LANG=zh', "/DIR=`"$app`"", "/LOG=`"$log`"")
    $result = Start-Process -FilePath $Setup -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    if ($result.ExitCode -ne $Expected) { throw "$Step returned $($result.ExitCode); expected $Expected. Inspect $log" }
    Write-Output "$Step returned $Expected as expected."
}

function Assert-TestPayload([string]$Source) {
    $installedExe = Get-Item -LiteralPath "$app/lumaleaf_viewer.exe"
    if ($installedExe.VersionInfo.ProductVersion -ne (Get-Item -LiteralPath "$Source/lumaleaf_viewer.exe").VersionInfo.ProductVersion) {
        throw 'Installed executable version does not match the payload.'
    }
    foreach ($file in @(
        'lumaleaf_viewer.exe', 'flutter_windows.dll', 'data/app.so', 'data/icudtl.dat',
        'data/quirewise_image_sdk.dll', 'data/licenses/quirewise/LICENSE'
    )) {
        if ((Get-FileHash -LiteralPath "$Source/$file").Hash -ne (Get-FileHash -LiteralPath "$app/$file").Hash) {
            throw "Payload mismatch for $file"
        }
    }
    foreach ($file in @('unins000.exe', 'lumaleaf-installed.marker')) {
        if (-not (Test-Path -LiteralPath "$app/$file" -PathType Leaf)) { throw "Missing $file" }
    }
    if ((Test-Path -LiteralPath "$Source/native_assets.json") -ne (Test-Path -LiteralPath "$app/native_assets.json")) {
        throw 'The installed Flutter native asset manifest does not match the release.'
    }
    if (Test-Path -LiteralPath "$app/data/licenses/quirewise/UPSTREAM.md" -PathType Leaf) {
        if ((Get-FileHash -LiteralPath "$Source/data/licenses/quirewise/UPSTREAM.md").Hash -ne (Get-FileHash -LiteralPath "$app/data/licenses/quirewise/UPSTREAM.md").Hash) {
            throw 'Third-party provenance file was not installed intact.'
        }
    }
}

$first = New-TestSetup $old $oldVersion
$second = New-TestSetup $new $newVersion
try {
    Invoke-TestSetup $first 'install'
    Assert-TestPayload $old
    $sentinel = Join-Path $app 'keep-me.txt'
    [IO.File]::WriteAllText($sentinel, 'user file', [Text.UTF8Encoding]::new($false))
    Invoke-TestSetup $second 'upgrade'
    Assert-TestPayload $new
    Remove-Item -LiteralPath "$app/data/quirewise_image_sdk.dll"
    Invoke-TestSetup $second 'repair'
    Assert-TestPayload $new
    # Inno Setup exit code 7 indicates PrepareToInstall refused to continue.
    Invoke-TestSetup $first 'downgrade' 7
    Assert-TestPayload $new
    $uninstall = Start-Process -FilePath "$app/unins000.exe" -ArgumentList $silent -Wait -PassThru -WindowStyle Hidden
    if ($uninstall.ExitCode -ne 0) { throw "Uninstall failed ($($uninstall.ExitCode))." }
    if ([IO.File]::ReadAllText($sentinel) -ne 'user file') { throw 'Uninstall changed an unrelated file.' }
    if (Get-ChildItem -LiteralPath $app -Recurse -File -Force | Where-Object { $_.FullName -ne $sentinel }) {
        throw "Unexpected installed files after uninstall in $app"
    }
    Write-Output "Passed installer checks for $oldVersion -> $newVersion. Logs are in $workspace"
} catch {
    throw "Installer lifecycle test failed: $_ (logs in $workspace)"
}
