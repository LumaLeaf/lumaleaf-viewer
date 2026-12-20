[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SourceDir,
    [string]$Version
)

[Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$OutputEncoding = [Text.UTF8Encoding]::new($false)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# Isolated registry roots only. This test never touches the user's real image
# associations or Explorer choices and never launches the installed app.
$root = (Resolve-Path -LiteralPath "$PSScriptRoot/../..").Path
$source = (Resolve-Path -LiteralPath $SourceDir).Path
if (-not $Version) {
    $Version = (Get-Item -LiteralPath "$source/lumaleaf_viewer.exe").VersionInfo.ProductVersion
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw "Unexpected version: $Version" }
$workspace = (New-Item -ItemType Directory -Path "$root/build/installer-qa/association $([guid]::NewGuid())" -Force).FullName
$testRoot = 'HKCU:\Software\LumaLeaf\ViewerIsolatedTest'
$silent = @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/LANG=zh')
$extensions = @('.png', '.jpg', '.jpeg', '.qwir', '.qwb')
$progId = 'LumaLeaf.Viewer.Image'
$registeredName = 'LumaLeaf Viewer'

function Get-Value([string]$Path, [string]$Name) {
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        return $key.GetValue($Name, $null)
    } catch {
        return $null
    }
}

function Set-Value([string]$Path, [string]$Name, [string]$Value) {
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }
    New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType String -Force | Out-Null
}

function Set-DefaultValue([string]$Path, [string]$Value) {
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force -Value $Value | Out-Null
    } else {
        Set-Item -LiteralPath $Path -Value $Value
    }
}

function Get-RealState {
    $result = @{
        ProgId = (Test-Path -LiteralPath "HKCU:\Software\Classes\$progId")
        Capabilities = (Test-Path -LiteralPath 'HKCU:\Software\LumaLeaf\Viewer\Capabilities')
        Registered = Get-Value 'HKCU:\Software\RegisteredApplications' $registeredName
    }
    foreach ($extension in $extensions) {
        $result["OpenWith:$extension"] = Get-Value "HKCU:\Software\Classes\$extension\OpenWithProgids" $progId
        $result["Choice:$extension"] = Get-Value "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$extension\UserChoice" 'ProgId'
    }
    return $result
}

function Assert-RealUnchanged([hashtable]$Before, [string]$Step) {
    $after = Get-RealState
    foreach ($key in $Before.Keys) {
        if ($Before[$key] -ne $after[$key]) {
            throw "$Step changed the real association state ($key)."
        }
    }
}

function Assert-Sentinels([string]$Step) {
    if ((Get-Value "$testRoot\RegisteredApplications" 'ThirdParty') -ne 'Software\ThirdParty\Capabilities') {
        throw "$Step removed the third-party registered application."
    }
    if ($null -eq (Get-Value "$testRoot\Classes\.png\OpenWithProgids" 'ThirdParty')) {
        throw "$Step removed the third-party Open with entry."
    }
    if ((Get-Value "$testRoot\Classes\.png" '') -ne 'ThirdParty.Image') {
        throw "$Step changed a file extension default value."
    }
    if ((Get-Value "$testRoot\Classes\ThirdParty.Image\shell\open\command" '') -ne '"C:\Third Party\viewer.exe" "%1"') {
        throw "$Step removed the third-party ProgID command."
    }
}

function Assert-Association([string]$Directory, [string]$Step) {
    $exe = Join-Path $Directory 'lumaleaf_viewer.exe'
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "$Step did not install the Viewer executable." }
    if ((Get-Value "$testRoot\RegisteredApplications" $registeredName) -ne 'Software\LumaLeaf\ViewerIsolatedTest\Capabilities') {
        throw "$Step did not register the Viewer capabilities path."
    }
    if ((Get-Value "$testRoot\Capabilities" 'ApplicationName') -ne $registeredName) {
        throw "$Step did not write ApplicationName."
    }
    if (-not (Get-Value "$testRoot\Capabilities" 'ApplicationDescription')) {
        throw "$Step did not write ApplicationDescription."
    }
    if ((Get-Value "$testRoot\Capabilities\FileAssociations" '.png') -ne $progId) {
        throw "$Step did not map image formats to the stable ProgID."
    }
    foreach ($extension in $extensions) {
        if ((Get-Value "$testRoot\Capabilities\FileAssociations" $extension) -ne $progId) {
            throw "$Step did not map $extension in FileAssociations."
        }
        if ($null -eq (Get-Value "$testRoot\Classes\$extension\OpenWithProgids" $progId)) {
            throw "$Step did not add the $extension Open with candidate."
        }
    }
    if ((Get-Value "$testRoot\Capabilities" 'InstallPath') -ne $Directory) {
        throw "$Step did not record its install path for ownership checks."
    }
    if ((Get-Value "$testRoot\Classes\$progId\shell\open\command" '') -ne "`"$exe`" `"%1`"") {
        throw "$Step did not write a quoted open command for $exe."
    }
    if ((Get-Value "$testRoot\Capabilities" 'ApplicationIcon') -ne "`"$exe`",0") {
        throw "$Step did not preserve the application icon for $exe."
    }
    if ((Get-Value "$testRoot\Classes\$progId\DefaultIcon" '') -ne "`"$exe`",-102") {
        throw "$Step did not register the embedded image-document icon for $exe."
    }
}

function Assert-Removed([string]$Step) {
    if ($null -ne (Get-Value "$testRoot\RegisteredApplications" $registeredName)) {
        throw "$Step left the registered application value."
    }
    if (Test-Path -LiteralPath "$testRoot\Capabilities") {
        throw "$Step left the capabilities key."
    }
    if (Test-Path -LiteralPath "$testRoot\Classes\$progId") {
        throw "$Step left the ProgID key."
    }
    foreach ($extension in $extensions) {
        if ($null -ne (Get-Value "$testRoot\Classes\$extension\OpenWithProgids" $progId)) {
            throw "$Step left the $extension Open with candidate."
        }
    }
}

function New-Setup([string]$AppId, [string]$Tag) {
    & "$PSScriptRoot/build.ps1" -Version $Version -SourceDir $source -OutputDir $workspace -TestBuild -TestAppId $AppId -TestTag $Tag | Out-Host
    $setup = "$workspace/LumaLeaf-Viewer-v$Version-windows-x64-setup-isolated-test-$Tag.exe"
    if (-not (Test-Path -LiteralPath $setup -PathType Leaf)) { throw "Missing test setup $setup" }
    return $setup
}

function Invoke-Setup([string]$Setup, [string]$Directory, [string]$Step, [string[]]$Extra = @()) {
    $log = Join-Path $workspace "$Step.log"
    $arguments = $silent + @("/DIR=`"$Directory`"", "/LOG=`"$log`"") + $Extra
    $result = Start-Process -FilePath $Setup -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    if ($result.ExitCode -ne 0) { throw "$Step returned $($result.ExitCode). Inspect $log" }
}

function Invoke-Uninstall([string]$Directory, [string]$Step) {
    $log = Join-Path $workspace "$Step.log"
    $arguments = $silent + @("/LOG=`"$log`"")
    $result = Start-Process -FilePath "$Directory/unins000.exe" -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
    if ($result.ExitCode -ne 0) { throw "$Step returned $($result.ExitCode). Inspect $log" }
}

python "$PSScriptRoot/verify_template.py"
if ($LASTEXITCODE -ne 0) { throw 'The installer template check failed.' }
$real = Get-RealState

if (Test-Path -LiteralPath $testRoot) {
    Remove-Item -LiteralPath $testRoot -Recurse -Force
}

try {
    Set-Value "$testRoot\RegisteredApplications" 'ThirdParty' 'Software\ThirdParty\Capabilities'
    Set-Value "$testRoot\Classes\.png\OpenWithProgids" 'ThirdParty' ''
    Set-DefaultValue "$testRoot\Classes\.png" 'ThirdParty.Image'
    Set-DefaultValue "$testRoot\Classes\ThirdParty.Image\shell\open\command" '"C:\Third Party\viewer.exe" "%1"'

    # Build non-ASCII install folders from code points for Windows PowerShell 5.1.
    $cn = ([string][char]0x5B89) + ([string][char]0x88C5)
    $dirA = Join-Path $workspace ($cn + ' A\Viewer A')
    $dirB = Join-Path $workspace ($cn + ' B\Viewer B')
    $setupA = New-Setup 'LumaLeaf.Viewer.InstallationTest.A' 'a'
    $setupB = New-Setup 'LumaLeaf.Viewer.InstallationTest.B' 'b'

    Invoke-Setup $setupA $dirA 'install-a' @('/MERGETASKS=openwith')
    Assert-Association $dirA 'Fresh install A'
    Assert-Sentinels 'Fresh install A'
    Assert-RealUnchanged $real 'Fresh install A'

    Invoke-Setup $setupB $dirB 'install-b' @('/MERGETASKS=openwith')
    Assert-Association $dirB 'Upgrade to B'
    Assert-Sentinels 'Upgrade to B'
    Assert-RealUnchanged $real 'Upgrade to B'

    # The old copy no longer owns the command, so its uninstaller must leave B's
    # candidate, icon, capabilities and shared values untouched.
    Invoke-Uninstall $dirA 'uninstall-old-a'
    Assert-Association $dirB 'Old copy uninstall'
    Assert-Sentinels 'Old copy uninstall'
    Assert-RealUnchanged $real 'Old copy uninstall'

    # Reinstalling without the task is an explicit withdrawal of this app's own
    # entries. Shared and third-party values survive.
    Invoke-Setup $setupB $dirB 'withdraw-b' @('/MERGETASKS=!openwith')
    Assert-Removed 'Withdraw registration'
    Assert-Sentinels 'Withdraw registration'
    Assert-RealUnchanged $real 'Withdraw registration'

    Invoke-Setup $setupB $dirB 'restore-b' @('/MERGETASKS=openwith')
    Assert-Association $dirB 'Restore registration'
    Assert-Sentinels 'Restore registration'
    Assert-RealUnchanged $real 'Restore registration'

    Invoke-Uninstall $dirB 'uninstall-b'
    Assert-Removed 'Uninstall B'
    Assert-Sentinels 'Uninstall B'
    Assert-RealUnchanged $real 'Uninstall B'
} finally {
    if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}

$summary = @(
    "Association installer checks passed for $Version.",
    "Isolated root: $testRoot (removed)",
    "Real image/project associations and default choices unchanged.",
    "Logs: $workspace"
) -join [Environment]::NewLine
[IO.File]::WriteAllText("$workspace/summary.txt", $summary, [Text.UTF8Encoding]::new($false))
Write-Output $summary
