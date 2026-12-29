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
$extensions = @('.png', '.jpg', '.jpeg', '.apng', '.gif', '.webp', '.tif', '.tiff', '.bmp', '.qwir', '.qwb')
$registeredName = 'LumaLeaf Viewer'
$legacy = [pscustomobject]@{
    ProgId = 'LumaLeaf.Viewer.Image'
    Icon = 102
    Friendly = 'Image document'
}
$formats = @(
    [pscustomobject]@{ Label = 'PNG'; ProgId = 'LumaLeaf.Viewer.PNG'; Icon = 103; Friendly = 'PNG image'; Extensions = @('.png') }
    [pscustomobject]@{ Label = 'JPG'; ProgId = 'LumaLeaf.Viewer.JPEG'; Icon = 104; Friendly = 'JPG image'; Extensions = @('.jpg', '.jpeg') }
    [pscustomobject]@{ Label = 'QWIR'; ProgId = 'LumaLeaf.Viewer.QWIR'; Icon = 105; Friendly = 'QWIR project'; Extensions = @('.qwir') }
    [pscustomobject]@{ Label = 'QWB'; ProgId = 'LumaLeaf.Viewer.QWB'; Icon = 106; Friendly = 'QWB project'; Extensions = @('.qwb') }
    [pscustomobject]@{ Label = 'APNG'; ProgId = 'LumaLeaf.Viewer.APNG'; Icon = 107; Friendly = 'APNG image'; Extensions = @('.apng') }
    [pscustomobject]@{ Label = 'GIF'; ProgId = 'LumaLeaf.Viewer.GIF'; Icon = 108; Friendly = 'GIF image'; Extensions = @('.gif') }
    [pscustomobject]@{ Label = 'WEBP'; ProgId = 'LumaLeaf.Viewer.WEBP'; Icon = 109; Friendly = 'WebP image'; Extensions = @('.webp') }
    [pscustomobject]@{ Label = 'TIFF'; ProgId = 'LumaLeaf.Viewer.TIFF'; Icon = 110; Friendly = 'TIFF image'; Extensions = @('.tif', '.tiff') }
    [pscustomobject]@{ Label = 'BMP'; ProgId = 'LumaLeaf.Viewer.BMP'; Icon = 111; Friendly = 'BMP image'; Extensions = @('.bmp') }
)
$allProgIds = @($legacy.ProgId) + @($formats | ForEach-Object { $_.ProgId })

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
        Capabilities = (Test-Path -LiteralPath 'HKCU:\Software\LumaLeaf\Viewer\Capabilities')
        Registered = Get-Value 'HKCU:\Software\RegisteredApplications' $registeredName
    }
    foreach ($progId in $allProgIds) {
        $result["ProgId:$progId"] = (Test-Path -LiteralPath "HKCU:\Software\Classes\$progId")
    }
    foreach ($extension in $extensions) {
        $result["Choice:$extension"] = Get-Value "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$extension\UserChoice" 'ProgId'
        foreach ($progId in $allProgIds) {
            $result["OpenWith:$extension|$progId"] = Get-Value "HKCU:\Software\Classes\$extension\OpenWithProgids" $progId
        }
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

function Assert-ViewerProgId([string]$Directory, [pscustomobject]$Entry, [string]$Step) {
    $exe = Join-Path $Directory 'lumaleaf_viewer.exe'
    $key = "$testRoot\Classes\$($Entry.ProgId)"
    if ((Get-Value $key '') -ne $Entry.Friendly) {
        throw "$Step wrote the wrong friendly type name for $($Entry.ProgId)."
    }
    if ((Get-Value "$key\shell\open\command" '') -ne "`"$exe`" `"%1`"") {
        throw "$Step did not write a quoted open command for $exe in $($Entry.ProgId)."
    }
    if ((Get-Value "$key\DefaultIcon" '') -ne "`"$exe`",-$($Entry.Icon)") {
        throw "$Step registered the wrong embedded document icon resource for $($Entry.ProgId)."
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
    if ((Get-Value "$testRoot\Capabilities" 'InstallPath') -ne $Directory) {
        throw "$Step did not record its install path for ownership checks."
    }
    if ((Get-Value "$testRoot\Capabilities" 'ApplicationIcon') -ne "`"$exe`",0") {
        throw "$Step did not preserve the application icon for $exe."
    }

    $seenExtensions = @()
    foreach ($format in $formats) {
        Assert-ViewerProgId $Directory $format $Step
        foreach ($extension in $format.Extensions) {
            $seenExtensions += $extension
            if ((Get-Value "$testRoot\Capabilities\FileAssociations" $extension) -ne $format.ProgId) {
                throw "$Step did not map $extension to $($format.ProgId) in FileAssociations."
            }
            if ($null -eq (Get-Value "$testRoot\Classes\$extension\OpenWithProgids" $format.ProgId)) {
                throw "$Step did not add the $extension Open with candidate for $($format.ProgId)."
            }
            if ($null -ne (Get-Value "$testRoot\Classes\$extension\OpenWithProgids" $legacy.ProgId)) {
                throw "$Step left the legacy Open with candidate on $extension."
            }
            if ((Get-Value "$testRoot\Capabilities\FileAssociations" $extension) -eq $legacy.ProgId) {
                throw "$Step left $extension mapped to the legacy ProgID."
            }
        }
    }
    if ((@($seenExtensions | Sort-Object) -join ',') -ne (@($extensions | Sort-Object) -join ',')) {
        throw "$Step did not cover every supported extension exactly once."
    }

    # The legacy ProgID stays registered so choices made with v0.1.1 keep
    # working, but it is no longer offered as a new Open with candidate.
    Assert-ViewerProgId $Directory $legacy $Step
}

function Assert-Removed([string]$Step) {
    if ($null -ne (Get-Value "$testRoot\RegisteredApplications" $registeredName)) {
        throw "$Step left the registered application value."
    }
    if (Test-Path -LiteralPath "$testRoot\Capabilities") {
        throw "$Step left the capabilities key."
    }
    foreach ($progId in $allProgIds) {
        if (Test-Path -LiteralPath "$testRoot\Classes\$progId") {
            throw "$Step left the $progId key."
        }
        foreach ($extension in $extensions) {
            if ($null -ne (Get-Value "$testRoot\Classes\$extension\OpenWithProgids" $progId)) {
                throw "$Step left the $extension / $progId Open with candidate."
            }
        }
    }
}

function Seed-LegacyAssociation([string]$Directory) {
    # Reproduce the registration written by the published v0.1.1 installer in
    # the isolated root only: one Image ProgID offered for all extensions.
    $exe = Join-Path $Directory 'lumaleaf_viewer.exe'
    $legacyKey = "$testRoot\Classes\$($legacy.ProgId)"
    Set-DefaultValue $legacyKey $legacy.Friendly
    Set-DefaultValue "$legacyKey\DefaultIcon" "`"$exe`",-$($legacy.Icon)"
    Set-DefaultValue "$legacyKey\shell\open\command" "`"$exe`" `"%1`""
    Set-Value "$testRoot\Capabilities" 'ApplicationName' $registeredName
    Set-Value "$testRoot\Capabilities" 'ApplicationDescription' 'Legacy Viewer registration'
    Set-Value "$testRoot\Capabilities" 'ApplicationIcon' "`"$exe`",0"
    Set-Value "$testRoot\Capabilities" 'InstallPath' $Directory
    foreach ($extension in $extensions) {
        Set-Value "$testRoot\Classes\$extension\OpenWithProgids" $legacy.ProgId ''
        Set-Value "$testRoot\Capabilities\FileAssociations" $extension $legacy.ProgId
    }
    Set-Value "$testRoot\RegisteredApplications" $registeredName 'Software\LumaLeaf\ViewerIsolatedTest\Capabilities'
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

    Seed-LegacyAssociation $dirA
    if ($null -eq (Get-Value "$testRoot\Classes\.png\OpenWithProgids" $legacy.ProgId)) {
        throw 'The v0.1.1 association seed is incomplete.'
    }

    # Upgrading a v0.1.1 registration: new per-format entries replace the old
    # Open with candidates and FileAssociations, while the legacy ProgID stays
    # registered for an existing default choice and third-party values survive.
    Invoke-Setup $setupA $dirA 'upgrade-legacy-a' @('/MERGETASKS=openwith')
    Assert-Association $dirA 'Upgrade from v0.1.1 registration'
    Assert-Sentinels 'Upgrade from v0.1.1 registration'
    Assert-RealUnchanged $real 'Upgrade from v0.1.1 registration'

    Invoke-Setup $setupB $dirB 'install-b' @('/MERGETASKS=openwith')
    Assert-Association $dirB 'Upgrade to B'
    Assert-Sentinels 'Upgrade to B'
    Assert-RealUnchanged $real 'Upgrade to B'

    # The old copy no longer owns the registration, so its uninstaller must
    # leave B's candidates, icons, capabilities and shared values untouched.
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

    # A clean install with no legacy state reaches the same per-format layout.
    Invoke-Setup $setupB $dirB 'fresh-install-b' @('/MERGETASKS=openwith')
    Assert-Association $dirB 'Fresh install'
    Assert-Sentinels 'Fresh install'
    Assert-RealUnchanged $real 'Fresh install'
    Invoke-Uninstall $dirB 'uninstall-fresh-b'
    Assert-Removed 'Uninstall fresh install'
    Assert-Sentinels 'Uninstall fresh install'
    Assert-RealUnchanged $real 'Uninstall fresh install'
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
