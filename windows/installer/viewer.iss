#define ViewerName "LumaLeaf Viewer"
#define ViewerExe "lumaleaf_viewer.exe"
#define ViewerUrl "https://github.com/LumaLeaf/lumaleaf-viewer"

; Registration identity. Keep the stable ProgID, RegisteredApplications name
; and AppId unless a future release deliberately owns a migration.
#ifdef IsolatedTest
  #define ClassesRoot "Software\LumaLeaf\ViewerIsolatedTest\Classes"
  #define CapabilitiesRoot "Software\LumaLeaf\ViewerIsolatedTest\Capabilities"
  #define RegisteredApplicationsRoot "Software\LumaLeaf\ViewerIsolatedTest\RegisteredApplications"
#else
  #define ClassesRoot "Software\Classes"
  #define CapabilitiesRoot "Software\LumaLeaf\Viewer\Capabilities"
  #define RegisteredApplicationsRoot "Software\RegisteredApplications"
#endif

[Setup]
#ifdef IsolatedTest
#ifndef TestAppId
  #define TestAppId "LumaLeaf.Viewer.InstallationTest"
#endif
AppId={#TestAppId}
CreateUninstallRegKey=no
UsePreviousAppDir=no
DefaultDirName={tmp}\LumaLeaf Viewer Isolated Test
#else
AppId={{B9DEC0A7-E021-42D6-9DA1-3444DB23A6A4}
DefaultDirName={localappdata}\Programs\{#ViewerName}
ChangesAssociations=yes
#endif
AppName={#ViewerName}
AppVersion={#ViewerVersion}
AppPublisher=LumaLeaf
AppPublisherURL={#ViewerUrl}
AppSupportURL={#ViewerUrl}/issues
AppUpdatesURL={#ViewerUrl}/releases/latest
VersionInfoVersion={#ViewerVersion}.0
VersionInfoDescription={#ViewerName} Setup
VersionInfoProductName={#ViewerName}
UninstallDisplayIcon={app}\{#ViewerExe}
SetupIconFile=..\runner\resources\app_icon.ico
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern dynamic
DisableProgramGroupPage=yes
DisableDirPage=auto
DisableReadyPage=yes
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
CloseApplicationsFilter={#ViewerExe}
RestartApplications=no
ShowLanguageDialog=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "zh"; MessagesFile: "{#ChineseMessages}"

[CustomMessages]
en.AddOpenWith=Show LumaLeaf Viewer in the Open with menu for PNG, JPEG, APNG, GIF, WebP, TIFF, BMP, QWIR and QWB documents
zh.AddOpenWith=在 PNG、JPEG、APNG、GIF、WebP、TIFF、BMP、QWIR 与 QWB 文档的“打开方式”中显示 LumaLeaf Viewer
en.AppDescription=View supported images and projects with LumaLeaf Viewer.
zh.AppDescription=使用 LumaLeaf Viewer 查看受支持的图片与工程。
en.DefaultAppsLink=Set default image app in Windows
zh.DefaultAppsLink=在 Windows 中设置默认图片应用
en.NewerInstalled=A newer version is already installed in this folder. Please use a newer installer.
zh.NewerInstalled=该目录已安装更高版本的 LumaLeaf Viewer，请使用更新的安装包。
en.RemoveAssociationWarning=If LumaLeaf Viewer is your default app for supported image or project documents, removing its registration makes those associations stop working until Windows or another app takes over. Continue?
zh.RemoveAssociationWarning=如果 LumaLeaf Viewer 当前是受支持图片或工程文档的默认应用，撤销注册会使这些关联失效，直到 Windows 或其他应用接管。是否继续？
en.UninstallAssociationWarning=LumaLeaf Viewer is registered for supported image and project documents. Uninstalling removes only its own entries; Windows keeps your current default choices untouched. Continue?
zh.UninstallAssociationWarning=LumaLeaf Viewer 已注册为受支持的图片与工程文档应用。卸载只移除本应用自己的条目，不会改动你在 Windows 中当前的选择。是否继续？

[Files]
Source: "{#ReleaseDir}\{#ViewerExe}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#ReleaseDir}\native_assets.json"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist
Source: "{#ReleaseDir}\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "lumaleaf-installed.marker"; DestDir: "{app}"; Flags: ignoreversion

[Tasks]
#ifndef IsolatedTest
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked
#endif
Name: "openwith"; Description: "{cm:AddOpenWith}"

#ifndef IsolatedTest
[Icons]
Name: "{userprograms}\{#ViewerName}"; Filename: "{app}\{#ViewerExe}"; WorkingDir: "{app}"
Name: "{userdesktop}\{#ViewerName}"; Filename: "{app}\{#ViewerExe}"; WorkingDir: "{app}"; Tasks: desktopicon
#endif

[Registry]
; Offer Viewer as an optional Open with app. Never write a file extension's
; default value, Explorer UserChoice, or another application's ProgID.
; Only this installation removes its own values, and only while it owns them.
; Each supported format has its own ProgID and embedded document icon so that
; Explorer shows the matching accent colour and lettermark once Viewer is the
; chosen default for that format. The legacy Image ProgID stays registered for
; default choices made by v0.1.1 and earlier; it is no longer offered as a new
; Open with candidate.
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.Image"; ValueType: string; ValueName: ""; ValueData: "Image document"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.Image\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-102"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.Image\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.APNG"; ValueType: string; ValueName: ""; ValueData: "APNG image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.GIF"; ValueType: string; ValueName: ""; ValueData: "GIF image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.WEBP"; ValueType: string; ValueName: ""; ValueData: "WebP image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.TIFF"; ValueType: string; ValueName: ""; ValueData: "TIFF image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.BMP"; ValueType: string; ValueName: ""; ValueData: "BMP image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.PNG"; ValueType: string; ValueName: ""; ValueData: "PNG image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.APNG\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-107"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.GIF\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-108"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.WEBP\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-109"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.TIFF\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-110"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.BMP\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-111"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.PNG\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-103"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.APNG\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.GIF\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.WEBP\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.TIFF\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.BMP\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.PNG\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.JPEG"; ValueType: string; ValueName: ""; ValueData: "JPG image"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.JPEG\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-104"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.JPEG\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.QWIR"; ValueType: string; ValueName: ""; ValueData: "QWIR project"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.QWIR\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-105"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.QWIR\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.QWB"; ValueType: string; ValueName: ""; ValueData: "QWB project"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.QWB\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"",-106"; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\LumaLeaf.Viewer.QWB\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#ViewerExe}"" ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.apng\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.APNG"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.gif\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.GIF"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.webp\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.WEBP"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.tif\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.TIFF"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.tiff\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.TIFF"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.bmp\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.BMP"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.png\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.PNG"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.jpg\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.JPEG"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.jpeg\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.JPEG"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.qwir\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.QWIR"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#ClassesRoot}\.qwb\OpenWithProgids"; ValueType: string; ValueName: "LumaLeaf.Viewer.QWB"; ValueData: ""; Tasks: openwith
Root: HKCU; Subkey: "{#RegisteredApplicationsRoot}"; ValueType: string; ValueName: "LumaLeaf Viewer"; ValueData: "{#CapabilitiesRoot}"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationName"; ValueData: "LumaLeaf Viewer"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "{cm:AppDescription}"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationIcon"; ValueData: """{app}\{#ViewerExe}"",0"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "InstallPath"; ValueData: "{app}"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".apng"; ValueData: "LumaLeaf.Viewer.APNG"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".gif"; ValueData: "LumaLeaf.Viewer.GIF"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".webp"; ValueData: "LumaLeaf.Viewer.WEBP"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".tif"; ValueData: "LumaLeaf.Viewer.TIFF"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".tiff"; ValueData: "LumaLeaf.Viewer.TIFF"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".bmp"; ValueData: "LumaLeaf.Viewer.BMP"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".png"; ValueData: "LumaLeaf.Viewer.PNG"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".jpg"; ValueData: "LumaLeaf.Viewer.JPEG"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".jpeg"; ValueData: "LumaLeaf.Viewer.JPEG"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".qwir"; ValueData: "LumaLeaf.Viewer.QWIR"; Tasks: openwith
Root: HKCU; Subkey: "{#CapabilitiesRoot}\FileAssociations"; ValueType: string; ValueName: ".qwb"; ValueData: "LumaLeaf.Viewer.QWB"; Tasks: openwith

#ifndef IsolatedTest
[Run]
; The finish-page link is a separate opt-in. It never runs after a silent,
; upgrade, repair or unregistered install.
Filename: "ms-settings:defaultapps"; Description: "{cm:DefaultAppsLink}"; Flags: postinstall shellexec runasoriginaluser nowait skipifsilent unchecked; Check: OfferDefaultApps
Filename: "{app}\{#ViewerExe}"; WorkingDir: "{app}"; Description: "{cm:LaunchProgram,{#ViewerName}}"; Flags: postinstall nowait skipifsilent
#endif

[Code]
const
  AssociationClasses = '{#ClassesRoot}';
  AssociationCapabilities = '{#CapabilitiesRoot}';
  AssociationRegisteredApps = '{#RegisteredApplicationsRoot}';
  AssociationRegisteredName = 'LumaLeaf Viewer';
  LegacyProgId = 'LumaLeaf.Viewer.Image';
#ifdef IsolatedTest
  IsolatedBuild = True;
#else
  IsolatedBuild = False;
#endif

var
  WasInstalled: Boolean;

function InitializeSetup(): Boolean;
begin
  WasInstalled := False;
  Result := True;
end;

function OwnsAssociation(): Boolean;
var
  InstalledTo: String;
begin
  // The install path is written next to the capabilities and compared with
  // this installation's own directory, never with another app's command.
  Result := RegQueryStringValue(HKCU, AssociationCapabilities, 'InstallPath',
    InstalledTo) and
    (CompareText(InstalledTo, ExpandConstant('{app}')) = 0);
end;

function IsViewerProgId(const Value: String): Boolean;
begin
  Result := (CompareText(Value, LegacyProgId) = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.APNG') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.GIF') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.WEBP') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.TIFF') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.BMP') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.PNG') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.JPEG') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.QWIR') = 0) or
    (CompareText(Value, 'LumaLeaf.Viewer.QWB') = 0);
end;

function IsDefaultFor(Extension: String): Boolean;
var
  Value: String;
  UserChoicePath: String;
begin
  UserChoicePath := 'Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\' +
    Extension + '\UserChoice';
  Result := RegQueryStringValue(HKCU, UserChoicePath, 'ProgId', Value) and
    IsViewerProgId(Value);
end;

function MayBeDefault(): Boolean;
begin
  Result := IsDefaultFor('.png') or IsDefaultFor('.jpg') or
    IsDefaultFor('.apng') or
    IsDefaultFor('.gif') or
    IsDefaultFor('.webp') or
    IsDefaultFor('.tif') or IsDefaultFor('.tiff') or IsDefaultFor('.bmp') or
    IsDefaultFor('.jpeg') or IsDefaultFor('.qwir') or IsDefaultFor('.qwb');
end;

procedure RemoveOpenWithCandidate(const Extension, ProgId: String);
begin
  RegDeleteValue(HKCU, AssociationClasses + '\' + Extension + '\OpenWithProgids', ProgId);
end;

procedure RemoveProgId(const ProgId: String);
begin
  if RegKeyExists(HKCU, AssociationClasses + '\' + ProgId) then
    RegDeleteKeyIncludingSubkeys(HKCU, AssociationClasses + '\' + ProgId);
end;

{ v0.1.1 offered one Image ProgID to every extension. The new install keeps its
  ProgID for existing default choices, but must stop offering it as a candidate. }
procedure RemoveLegacyOpenWithCandidates();
begin
  Log('Removing legacy Open with candidates for: ' + LegacyProgId);
  RemoveOpenWithCandidate('.apng', LegacyProgId);
  RemoveOpenWithCandidate('.gif', LegacyProgId);
  RemoveOpenWithCandidate('.webp', LegacyProgId);
  RemoveOpenWithCandidate('.tif', LegacyProgId);
  RemoveOpenWithCandidate('.tiff', LegacyProgId);
  RemoveOpenWithCandidate('.bmp', LegacyProgId);
  RemoveOpenWithCandidate('.png', LegacyProgId);
  RemoveOpenWithCandidate('.jpg', LegacyProgId);
  RemoveOpenWithCandidate('.jpeg', LegacyProgId);
  RemoveOpenWithCandidate('.qwir', LegacyProgId);
  RemoveOpenWithCandidate('.qwb', LegacyProgId);
end;

procedure RemoveOwnedAssociation();
begin
  Log('Association cleanup for: ' + ExpandConstant('{app}'));
  // A newer copy may own the same ProgIDs. If its InstallPath is registered,
  // the old uninstaller or an unselected optional task must leave everything alone.
  if not OwnsAssociation() then
  begin
    Log('Association not owned; nothing removed.');
    Exit;
  end;
  Log('Association owned; removing this copy''s values.');
  RemoveOpenWithCandidate('.apng', 'LumaLeaf.Viewer.APNG');
  RemoveOpenWithCandidate('.gif', 'LumaLeaf.Viewer.GIF');
  RemoveOpenWithCandidate('.webp', 'LumaLeaf.Viewer.WEBP');
  RemoveOpenWithCandidate('.tif', 'LumaLeaf.Viewer.TIFF');
  RemoveOpenWithCandidate('.tiff', 'LumaLeaf.Viewer.TIFF');
  RemoveOpenWithCandidate('.bmp', 'LumaLeaf.Viewer.BMP');
  RemoveOpenWithCandidate('.png', 'LumaLeaf.Viewer.PNG');
  RemoveOpenWithCandidate('.apng', LegacyProgId);
  RemoveOpenWithCandidate('.gif', LegacyProgId);
  RemoveOpenWithCandidate('.webp', LegacyProgId);
  RemoveOpenWithCandidate('.tif', LegacyProgId);
  RemoveOpenWithCandidate('.tiff', LegacyProgId);
  RemoveOpenWithCandidate('.bmp', LegacyProgId);
  RemoveOpenWithCandidate('.png', LegacyProgId);
  RemoveOpenWithCandidate('.jpg', 'LumaLeaf.Viewer.JPEG');
  RemoveOpenWithCandidate('.jpg', LegacyProgId);
  RemoveOpenWithCandidate('.jpeg', 'LumaLeaf.Viewer.JPEG');
  RemoveOpenWithCandidate('.jpeg', LegacyProgId);
  RemoveOpenWithCandidate('.qwir', 'LumaLeaf.Viewer.QWIR');
  RemoveOpenWithCandidate('.qwir', LegacyProgId);
  RemoveOpenWithCandidate('.qwb', 'LumaLeaf.Viewer.QWB');
  RemoveOpenWithCandidate('.qwb', LegacyProgId);
  RegDeleteValue(HKCU, AssociationRegisteredApps, AssociationRegisteredName);
  if RegKeyExists(HKCU, AssociationCapabilities) then
    RegDeleteKeyIncludingSubkeys(HKCU, AssociationCapabilities);
  RemoveProgId(LegacyProgId);
  RemoveProgId('LumaLeaf.Viewer.APNG');
  RemoveProgId('LumaLeaf.Viewer.GIF');
  RemoveProgId('LumaLeaf.Viewer.WEBP');
  RemoveProgId('LumaLeaf.Viewer.TIFF');
  RemoveProgId('LumaLeaf.Viewer.BMP');
  RemoveProgId('LumaLeaf.Viewer.PNG');
  RemoveProgId('LumaLeaf.Viewer.JPEG');
  RemoveProgId('LumaLeaf.Viewer.QWIR');
  RemoveProgId('LumaLeaf.Viewer.QWB');
end;

function OfferDefaultApps(): Boolean;
begin
  Result := (not WasInstalled) and WizardIsTaskSelected('openwith');
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if IsolatedBuild or WizardSilent or (CurPageID <> wpSelectTasks) then
    Exit;
  WasInstalled := FileExists(ExpandConstant('{app}\lumaleaf-installed.marker'));
  if (not WizardIsTaskSelected('openwith')) and OwnsAssociation() and
     MayBeDefault() then
    Result := MsgBox(ExpandConstant('{cm:RemoveAssociationWarning}'),
      mbConfirmation, MB_YESNO) = IDYES;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  Log('CurStepChanged: ' + IntToStr(Ord(CurStep)));
  if CurStep = ssInstall then
    WasInstalled := FileExists(ExpandConstant('{app}\lumaleaf-installed.marker'));
  if CurStep = ssPostInstall then
  begin
    if WizardIsTaskSelected('openwith') then
    begin
      if OwnsAssociation() then
        RemoveLegacyOpenWithCandidates();
    end
    else
      RemoveOwnedAssociation();
  end;
end;

function InitializeUninstall(): Boolean;
begin
  Result := True;
  if IsolatedBuild or UninstallSilent then
    Exit;
  if OwnsAssociation() and MayBeDefault() then
    Result := MsgBox(ExpandConstant('{cm:UninstallAssociationWarning}'),
      mbConfirmation, MB_YESNO) = IDYES;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    RemoveOwnedAssociation();
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Existing, Incoming: Int64;
begin
  Result := '';
  { Compare the three release components only, allowing same-version repairs. }
  if GetPackedVersion(ExpandConstant('{app}\{#ViewerExe}'), Existing) and
     StrToVersion('{#ViewerVersion}.65535', Incoming) and
     (ComparePackedVersion(Existing, Incoming) > 0) then
    Result := CustomMessage('NewerInstalled');
end;
